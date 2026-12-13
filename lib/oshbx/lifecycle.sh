# shellcheck shell=bash

# Copy $2 from $1 into $3 following symlinks; dangling links are skipped because cp -rL aborts on them.
cp_follow() {
  (cd -- "$1" && find -L "./$2" -type d -exec mkdir -p -- "$3"/{} \; &&
    find -L "./$2" -type f -print0 | xargs -0 -r cp --parents -t "$3")
}

chain_stages() {
  local name
  BASE_DIR="$OSHBX_CFG/bases/$BASE"
  [[ -d "$BASE_DIR" ]] || die "the base ${BASE} is not in ${OSHBX_CFG}/bases: the bases there are$(bases_there)." \
    "Copy one there from the bases/ of the oshbx repository, or name one that is with base= in ${OSHBX_CFG}/config"
  [[ -f "$BASE_DIR/Dockerfile" ]] || die "the base ${BASE} has no Dockerfile: ${BASE_DIR}/Dockerfile"
  CHAIN=("base/$BASE") CHAIN_DIRS=("$BASE_DIR")
  for name in "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"; do
    [[ -d "${OSHBX_DIR[$name]}/image" ]] || continue
    [[ -f "${OSHBX_DIR[$name]}/image/Dockerfile" ]] || die "the layer of ${name} has no Dockerfile:" \
      "${OSHBX_DIR[$name]}/image/Dockerfile (add one, or remove the image directory)"
    CHAIN+=("layer/$name") CHAIN_DIRS+=("${OSHBX_DIR[$name]}/image")
  done
}

bases_there() {
  local d there=""
  for d in "$OSHBX_CFG"/bases/*; do
    [[ -d "$d" ]] || continue
    there+=" ${d##*/}"
  done
  [[ -n "$there" ]] && printf '%s' "$there" || printf ' none'
}

stage_hash() {
  {
    printf '%s\n' "$2"
    (cd -- "$1" && find -L . -type f -exec sha256sum {} + | LC_ALL=C sort | sha256sum)
  } |
    sha256sum | cut -c1-12
}

chain_inputs() {
  local i
  CHAIN_HASHES=()
  : >"$WORK/inputs"
  for i in "${!CHAIN[@]}"; do
    CHAIN_HASHES+=("$(stage_hash "${CHAIN_DIRS[$i]}" "${CHAIN[$i]}")") ||
      die "cannot read the files of the stage ${CHAIN[$i]} in ${CHAIN_DIRS[$i]}:" \
        "make them readable, or take the layer off"
    printf '%s %s\n' "${CHAIN[$i]}" "${CHAIN_HASHES[$i]}" >>"$WORK/inputs"
  done
  INPUTS="$(sha256sum <"$WORK/inputs" | cut -c1-12)"
}

build_chain() {
  local built i tag prev base_tag n=0
  BUILD_CACHE=()
  chain_inputs
  built="$(docker image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" || built=""
  if ((REBUILD)) || [[ "$built" != "$INPUTS" ]]; then
    # Mark unchecked so cleanup removes the tag if build or check_image fails.
    # shellcheck disable=SC2034
    IMAGE_UNCHECKED=1
    ((REBUILD)) && BUILD_CACHE=(--no-cache)
    log "image build: ${IMAGE} (inputs ${INPUTS})"
    base_tag="oshbx-base:${CHAIN_HASHES[0]}"
    prev="$base_tag"
    # Rebuild the base only when its hash changed, on --no-cache rebuild, or when it is the sole stage.
    if ((REBUILD)) || ((${#CHAIN[@]} == 1)) || ! docker image inspect "$base_tag" >/dev/null 2>&1; then
      ((${#CHAIN[@]} != 1)) || prev="$IMAGE"
      stage_build "$prev" "$BASE_DIR" "" ||
        die "the base ${BASE} does not build: Docker said so above. No sandbox was created"
    fi
    for ((i = 1; i < ${#CHAIN[@]}; i++)); do
      n=$((n + 1))
      if ((i + 1 == ${#CHAIN[@]})); then tag="$IMAGE"; else
        tag="oshbx-tmp-$$-$n"
        TMP_TAGS+=("$tag")
      fi
      log "image build: layer ${CHAIN[$i]#*/}"
      stage_build "$tag" "${CHAIN_DIRS[$i]}" "$prev" ||
        die "the layer ${CHAIN[$i]#*/} does not build: Docker said so above. No sandbox was created"
      prev="$tag"
    done
    rm_tmp_tags
    check_image
  fi
  image_user
}

stage_build() {
  local tag=$1 dir=$2 on=$3 stage
  local -a args=()
  STAGE_N=$((STAGE_N + 1))
  stage="$WORK/stage-$STAGE_N"
  mkdir -- "$stage"
  cp_follow "$dir" . "$stage" || die "cannot copy the files of ${dir} into the build: make them readable"
  [[ -z "$on" ]] || args+=(--build-arg "BASE=$on")
  [[ "$tag" != "$IMAGE" ]] || args+=(--label "oshbx.inputs=$INPUTS")
  step true docker build "${BUILD_CACHE[@]}" "${args[@]}" -t "$tag" "$stage" || {
    rm_tmp_tags
    return 1
  }
}

rm_tmp_tags() {
  ((${#TMP_TAGS[@]})) || return 0
  docker image rm "${TMP_TAGS[@]}" >/dev/null 2>&1 || true
  TMP_TAGS=()
}

image_user() {
  IMAGE_USER="$(docker image inspect -f '{{.Config.User}}' "$IMAGE" 2>/dev/null)" ||
    die "no image ${IMAGE}: run 'oshbx ${TOP}' to build it"
  [[ "$IMAGE_USER" =~ ^[0-9]+(:[0-9]+)?$ ]] ||
    image_check_failed "the user of the image ${IMAGE} is '${IMAGE_USER:-not set}', not a number." \
      "Set USER to a number in the base or in the last layer, then run 'oshbx rebuild ${TOP}'"
}

check_image() {
  # shellcheck disable=SC2034
  IMAGE_UNCHECKED=1
  log "image check: ${IMAGE}"
  docker run --rm --network none "$IMAGE" git --version >/dev/null ||
    image_check_failed "git --version does not run in ${IMAGE}, with no network"
  run_hook image_built
  IMAGE_UNCHECKED=""
}

# shellcheck disable=SC2034
image_check_failed() {
  IMAGE_UNCHECKED=1
  die "$*. The tag is removed, and the next oshbx builds the image again"
}

volume_create() {
  docker volume create --label openshell.ai/sandbox-attachable=true \
    --label openshell.ai/sandbox-attachable-workspace=default "$1" >/dev/null
}

# Create missing volumes; synced checkout volumes are recreated fresh and persisted ones chowned to IMAGE_USER.
volumes() {
  local m p v rest owner i
  owner="$IMAGE_USER"
  # shortcut: USER without a gid reuses uid as gid; set USER uid:gid in bases that need another group.
  [[ "$owner" == *:* ]] || owner="$owner:$owner"
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v rest <<<"$m"
    docker volume inspect "$v" >/dev/null 2>&1 || volume_create "$v"
  done
  for p in "${OSHBX_PERSIST[@]}"; do
    v="$SANDBOX_NAME-${p%% *}"
    if is_synced "$p" && docker volume inspect "$v" >/dev/null 2>&1; then
      # Wait for the deleted sandbox's container to release the volume.
      for ((i = 0; i < 30; i++)); do
        docker volume rm "$v" >/dev/null 2>&1 && break
        sleep 1
      done
      docker volume inspect "$v" >/dev/null 2>&1 &&
        die "cannot remove the volume ${v}, which held the checkout of a former sandbox: something still uses it." \
          "Remove that, then run oshbx again"
    fi
    docker volume inspect "$v" >/dev/null 2>&1 && continue
    volume_create "$v"
    docker run --rm --user 0:0 --cap-drop ALL --cap-add CHOWN --network none --read-only \
      --security-opt no-new-privileges:true --entrypoint /bin/chown -v "$v:/v" "$IMAGE" "$owner" /v ||
      die "cannot make the volume ${v} the property of user ${owner}: is /bin/chown in the image?"
  done
}

synced_volumes_rm() {
  local v
  while IFS= read -r v; do docker volume rm "$v" >/dev/null 2>&1 || true; done < <(
    docker volume ls --quiet 2>/dev/null | grep -E "^${SANDBOX_NAME}-checkout(\.|$)"
  )
}

# Pass $1 to omit synced checkouts when hashing the layout marker, since removed checkouts do not force replacement.
mounts_json() {
  local m rest p ro sep=""
  printf '{"docker":{"mounts":['
  for m in "${OSHBX_MOUNTS[@]}"; do
    rest="${m% *}"
    ro=false
    [[ "${m##* }" != ro ]] || ro=true
    printf '%s{"type":"volume","source":"%s","target":"%s","read_only":%s}' "$sep" "${rest%% *}" "${rest#* }" "$ro"
    sep=,
  done
  for p in "${OSHBX_PERSIST[@]}"; do
    [[ -z "${1:-}" ]] || ! is_synced "$p" || continue
    printf '%s{"type":"volume","source":"%s-%s","target":"%s","read_only":false}' "$sep" "$SANDBOX_NAME" \
      "${p%% *}" "${p#* }"
    sep=,
  done
  printf ']}}'
}

create_sandbox() {
  local -a providers=()
  local profile id synced
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    osx provider get "$id" >/dev/null 2>&1 || die "provider ${id} not found: run 'oshbx setup'"
    providers+=(--provider "$id")
  done
  log "sandbox create: ${SANDBOX_NAME} (repo ${TOP} -> ${TARGET})"
  volumes
  # Write an empty state file before creating the sandbox so oshbx recognizes it as its own.
  save_state "" "" "" || die "cannot write the state file ${STATE}: ${SANDBOX_NAME} is not created"
  synced="$(
    IFS=,
    printf '%s' "${OSHBX_SYNCED[*]}"
  )"
  # Run via step so signals trigger create_cut, since the gateway continues creating after --detach is interrupted.
  step create_cut openshell sandbox create --detach --from "$IMAGE" "${providers[@]}" --policy "$POLICY" \
    --driver-config-json "$(mounts_json)" --name "$SANDBOX_NAME" --annotation "oshbx-repo=$TOP" \
    --annotation "oshbx-sync=$synced" || {
      GONE=sandbox
      return 1
    }
  SANDBOX_UP=1
  rsh marker "$MARKER"
}

create_cut() {
  local i rc
  for ((i = 0; i < 10; i++)); do
    osx sandbox delete "$SANDBOX_NAME" >/dev/null 2>&1 && return 0
    sleep 1
  done
  rc=0
  sandbox_info >/dev/null 2>&1 || rc=$?
  ((rc != 0)) ||
    echo "WARNING: the creation of ${SANDBOX_NAME} was cut short, and it could not be removed." \
      "If 'oshbx ls' names it, delete it with 'openshell sandbox delete ${SANDBOX_NAME}'" >&2
}

unsynced() {
  local have
  [[ -n "$(state base_tree)" ]] || return 1
  have="$(rsh unsynced "$TARGET" 2>/dev/null)" || return 0
  [[ "$have" != "$(state base_tree)"$'\n'"$(state host_head)" ]]
}

recreate_sandbox() {
  local st dir sdir rc
  if [[ ! -f "$STATE" ]]; then
    unknown_sandbox deleted
  elif unsynced; then
    die "${SANDBOX_NAME} holds unsynced work or cannot be read; nothing was deleted." \
      "Pull it with 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop it"
  fi
  # Check all extra checkouts too, including ones no longer declared by plugins.
  for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
    [[ -f "$st" ]] || continue
    dir="$(state dir "$st")"
    rc=0
    sdir="$(checkout_target "$st")" || rc=$?
    ((rc != 2)) || continue
    ((rc == 0)) ||
      die "${st##*/} names no sandbox directory; nothing was deleted." \
        "Delete the file to drop what the sandbox holds of that checkout, or pull with the version that wrote it"
    rc=0
    in_checkout "$dir" "$st" "$sdir" unsynced || rc=$?
    if ((rc == 2)); then
      die "the host checkout ${dir} of ${st##*/} is gone; nothing was deleted." \
        "Restore it and run 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop the work"
    fi
    ((rc == 1)) || die "the checkout of ${st##*/} in ${SANDBOX_NAME} holds unsynced work or cannot be read;" \
      "nothing was deleted. Run 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop the work"
  done
  log "$1: replacing ${SANDBOX_NAME}"
  osx sandbox delete "$SANDBOX_NAME" >/dev/null || return 1
  # Clear SANDBOX_UP so EXIT will not try to stop the deleted sandbox if create_sandbox fails.
  SANDBOX_UP=""
  rm -f -- "$STATE_DIR/$SANDBOX_NAME."*.env
  create_sandbox
}

# Print sandbox info; returns 2 if not found, 1 if unreadable.
sandbox_info() {
  local info
  if ! info="$(osx sandbox get "$SANDBOX_NAME" 2>"$WORK/stderr")"; then
    if grep -q 'sandbox not found' "$WORK/stderr"; then return 2; fi
    cat "$WORK/stderr" >&2
    echo "ERROR: cannot read sandbox ${SANDBOX_NAME}" >&2
    return 1
  fi
  printf '%s\n' "$info"
}

stop_sandbox() {
  local rc=0
  [[ "$GONE" != sandbox ]] || return 0
  # Skip stopping if the sandbox does not exist yet or was already deleted.
  if [[ -z "$SANDBOX_UP" ]]; then
    work_dir
    sandbox_info >/dev/null 2>&1 || rc=$?
    ((rc != 2)) || return 0
    SANDBOX_UP=1
  fi
  log "sandbox stop: ${SANDBOX_NAME}"
  osx sandbox stop "$SANDBOX_NAME" ||
    echo "WARNING: ${SANDBOX_NAME} is not stopped: run 'openshell sandbox stop ${SANDBOX_NAME}'" >&2
}

# List agents with active locks on this sandbox, optionally excluding lock path $1.
running_agents() {
  local lock agent
  local -A seen=()
  [[ -d "$STATE_DIR" ]] || return 0
  for lock in "$STATE_DIR/$SANDBOX_NAME."*.lock; do
    [[ -f "$lock" && "$lock" != "$STATE_DIR/$SANDBOX_NAME.sync.lock" ]] || continue
    [[ -z "${1:-}" || "$lock" != "$1" ]] || continue
    lock_held "$lock" || continue
    agent="${lock##*/}"
    agent="${agent#"$SANDBOX_NAME."}"
    agent="${agent%.lock}"
    agent="${agent%%.*}"
    [[ -z "${seen[$agent]+x}" ]] || continue
    seen["$agent"]=1
    printf '%s\n' "$agent"
  done
  return 0
}

lock_held() { (
  { exec 9<"$1"; } 2>/dev/null || exit 1
  ! flock -s -n 9
); }
agent_runs() {
  local lock
  for lock in "$STATE_DIR/$SANDBOX_NAME.$1.lock" "$STATE_DIR/$SANDBOX_NAME.$1."*.lock; do
    [[ -f "$lock" ]] && lock_held "$lock" && return 0
  done
  return 1
}
session_runs() { [[ -n "$(running_agents)" ]]; }
others_run() { [[ -n "$(running_agents "$SESSION_LOCK")" ]]; }

# Start the sandbox if not Ready; returns 2 when missing.
start_sandbox() {
  local info out phase
  info="$(sandbox_info)" || return $?
  SANDBOX_UP=1
  phase="$(awk '/Phase:/{print $NF; exit}' <<<"$info")"
  [[ "$phase" == Ready ]] && return 0
  # OpenShell requires stopping a sandbox in Error before starting it.
  [[ "$phase" != Error ]] || stop_sandbox
  log "sandbox start: ${SANDBOX_NAME}"
  if ! out="$(osx sandbox start "$SANDBOX_NAME" 2>&1)"; then
    echo "ERROR: sandbox ${SANDBOX_NAME} does not start" >&2
    [[ -n "$out" ]] && echo "$out" >&2
    return 1
  fi
}

network_fragments() {
  local name
  for name in "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"; do
    [[ -f "${OSHBX_DIR[$name]}/network.yaml" ]] || continue
    printf '%s\n' "${OSHBX_DIR[$name]}/network.yaml"
  done
}

assemble_policy() {
  local base_policy="$OSHBX_CFG/bases/$BASE/policy.yaml" f line key m v t mode any="" add=""
  local -A seen=()
  work_dir
  POLICY="$WORK/policy.yaml"
  [[ -f "$base_policy" ]] || die "the base ${BASE} has no policy.yaml: ${base_policy}." \
    "Copy the base's directory into ${OSHBX_CFG}/bases, from the bases/ of the oshbx repository"
  ! grep -q '^network_policies:' "$base_policy" ||
    die "${base_policy} holds network_policies: the policy.yaml of a base is the static half only." \
      "Move its rules into the network.yaml of an agent or a plugin"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    any=x
    ! grep -q '^network_middlewares:' "$f" || die "${f} declares network middlewares, which a fragment cannot." \
      "Take its network_middlewares line out"
    # Reject duplicate two-space policy keys across fragments before concatenating YAML.
    while IFS= read -r line; do
      [[ "$line" =~ ^"  "([a-z0-9_-]+): ]] || continue
      key="${BASH_REMATCH[1]}"
      [[ -z "${seen[$key]+x}" ]] || die "the key ${key} is in two network fragments: ${seen[$key]} and ${f}." \
        "Rename it in one of them"
      seen["$key"]="$f"
    done <"$f"
  done < <(network_fragments)
  {
    cat -- "$base_policy"
    [[ -z "$any" ]] || {
      printf 'network_policies:\n'
      while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        cat -- "$f"
      done < <(network_fragments)
    }
  } >"$POLICY"
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v t mode <<<"$m"
    [[ "$mode" != ro ]] || add+=" $t"
  done
  [[ -z "$add" ]] || policy_read_only "$add" "$base_policy"
  osx policy lint "$POLICY" ||
    die "the policy assembled for ${SANDBOX_NAME} does not pass 'openshell policy lint', which said so above." \
      "No sandbox was created"
}

# Append read-only mount targets ($1) to the single-line read_only list in $POLICY.
policy_read_only() {
  grep -q -E '^[[:space:]]*read_only:[[:space:]]*\[[^]]*\][[:space:]]*(#.*)?$' "$POLICY" ||
    die "${2} does not write read_only as a list on one line, and a volume is mounted read-only:" \
      "oshbx adds its target to that list." \
      "Write the list on one line in the base's policy.yaml"
  awk -v add="$1" '
    match($0, /^[[:space:]]*read_only:[[:space:]]*\[/) {
      rest = substr($0, RLENGTH + 1)
      c = index(rest, "]")
      list = substr(rest, 1, c - 1)
      tail = substr(rest, c)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", list)
      m = split(list, L, ",")
      n = split(add, A, " ")
      out = list
      for (i = 1; i <= n; i++) {
        there = 0
        for (j = 1; j <= m; j++) {
          t = L[j]
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
          if (t == A[i]) there = 1
        }
        if (!there) out = (out == "" ? "" : out ", ") A[i]
      }
      print substr($0, 1, RLENGTH) out tail
      next
    }
    { print }
  ' "$POLICY" >"$POLICY.new" && mv -f -- "$POLICY.new" "$POLICY"
}

# Synced checkouts are excluded from MARKER and checked against the sandbox annotation instead.
compute_marker() {
  MARKER="$LAYOUT $(docker image inspect -f '{{.Id}}' "$IMAGE") $({
    printf '%s\n' "$(mounts_json without-the-synced)"
    cat -- "$POLICY" "${PROFILE_FILES[@]}"
  } | sha256sum | cut -c1-12)"
}

preflight() {
  chain_stages
  profiles
  profiles_current ||
    die "run 'oshbx setup': a profile in ${PROFILES_DIR} changed or was added since the last setup, or there was none"
  work_dir
  command -v docker >/dev/null || die "docker not found"
  assemble_policy
}

reconcile() {
  local marker rc
  preflight
  build_chain
  compute_marker
  rc=0
  sandbox_info >/dev/null || rc=$?
  if ((rc == 2)); then
    create_sandbox
    return
  fi
  ((rc == 0)) || return 1
  log "sandbox exists: ${SANDBOX_NAME}"
  start_sandbox || recreate_sandbox "sandbox does not start"
  marker="$(rsh marker-read)" || die "cannot read the layout marker of ${SANDBOX_NAME} (is it running?)"
  why="$(replacement_reason "$marker")"
  if [[ -n "$why" ]]; then
    pull_all || die "not replacing ${SANDBOX_NAME}: the pull failed and its work would be deleted with it"
    recreate_sandbox "sandbox $why"
  fi
}

replacement_reason() {
  local missing rc=0
  [[ "$1" == "$MARKER" ]] || {
    echo "layout, image, mount or policy changed"; return 0
  }
  missing="$(unmounted_synced)" || rc=$?
  ((rc != 0)) || echo "no mount for ${missing}, a directory oshbx syncs"
}

# Print the first synced dir missing from the sandbox's oshbx-sync annotation (1 all present, 2 unreadable).
unmounted_synced() {
  local d noted
  noted="$(osx sandbox get "$SANDBOX_NAME" -o json 2>/dev/null)" || return 2
  noted=",$(jq -r '.annotations["oshbx-sync"] // empty' <<<"$noted"),"
  for d in "${OSHBX_SYNCED[@]}"; do
    [[ "$noted" == *",$d,"* ]] || {
      printf '%s\n' "$d"; return 0
    }
  done
  return 1
}

# Refuse joining if the image or sandbox would need a rebuild or replacement.
join_check() {
  local built marker why
  preflight
  chain_inputs
  built="$(docker image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" || built=""
  [[ "$built" == "$INPUTS" ]] ||
    join_refused "the image would be built again: a file of a layer changed since it was built" \
      "or an agent or a plugin with a layer was turned on"
  compute_marker
  marker="$(rsh marker-read)" || die "cannot read the layout marker of ${SANDBOX_NAME} (is it running?)"
  why="$(replacement_reason "$marker")"
  [[ -z "$why" ]] || join_refused "the sandbox would be replaced: $why"
}

join_refused() {
  local who
  who="$(running_agents "$SESSION_LOCK" | paste -sd' ' -)"
  die "$*, and a session of ${who} runs on ${SANDBOX_NAME}: a session that joins never rebuilds nor replaces." \
    "End that session, then start yours again"
}
