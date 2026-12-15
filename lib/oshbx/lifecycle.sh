# shellcheck shell=bash

# Copy $2 from $1 into $3, following symlinks. Skip dangling links, because cp -rL aborts on them.
# One cp per directory. GNU cp alone has --parents, which does it in one go.
cp_follow() {
  local d
  local -a files=()
  (cd -- "$1" && if [[ -d "./$2" ]]; then
    find -L "./$2" -type d -print0 | while IFS= read -r -d '' d; do
      mkdir -p -- "$3/$d"
      mapfile -d '' -t files < <(find -L "$d" -maxdepth 1 -type f -print0)
      if ((${#files[@]})); then cp -- "${files[@]}" "$3/$d/"; fi
    done
  elif [[ -f "./$2" ]]; then
    cp -- "./$2" "$3/"
  fi)
}

resolve_base() {
  local user_base="$OSHBX_CFG/bases/$BASE"
  if [[ -L "$user_base" && ! -e "$user_base" ]]; then
    die "bases/${BASE} is a link whose target is gone: ${user_base} -> $(readlink -- "$user_base")" \
      "(put the directory it points to back, or remove the link)"
  fi
  if [[ -d "$user_base" ]]; then
    BASE_DIR="$user_base"
  elif [[ -d "$OSHBX_ROOT/bases/$BASE" ]]; then
    BASE_DIR="$OSHBX_ROOT/bases/$BASE"
  else
    die "the base ${BASE} is not in ${OSHBX_CFG}/bases or ${OSHBX_ROOT}/bases: the bases there are$(bases_there)." \
      "Copy one into ${OSHBX_CFG}/bases, or name one that is with base= in ${OSHBX_CFG}/config"
  fi
}

chain_stages() {
  local name
  resolve_base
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
  local d name there=""
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    there+=" ${name}"
  done < <(
    for d in "$OSHBX_CFG"/bases/* "$OSHBX_ROOT"/bases/*; do
      [[ -d "$d" ]] || continue
      printf '%s\n' "${d##*/}"
    done | LC_ALL=C sort -u
  )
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
  # shellcheck disable=SC2034  # read by driver plugins and image_built hooks
  INPUTS="$(sha256sum <"$WORK/inputs" | cut -c1-12)"
}

check_image() {
  log "image check: ${IMAGE}"
  driver_call driver_image_run git --version >/dev/null ||
    image_check_failed "git --version does not run in ${IMAGE}, with no network"
  run_hook image_built
}

image_check_failed() {
  die "$*. The tag is removed, and the next oshbx builds the image again"
}

create_sandbox() {
  local -a providers=() source_args=() driver_args=()
  local profile id synced
  for profile in "${PROFILE_FILES[@]}"; do
    id="$(profile_id "$profile")"
    osx provider get "$id" >/dev/null 2>&1 || die "provider ${id} not found: run 'oshbx setup'"
    providers+=(--provider "$id")
  done
  if [[ -n "$CFG_FROM" ]]; then
    source_args=(--from "$CFG_FROM")
  elif [[ -n "$CFG_TEMPLATE" ]]; then
    source_args=(--template "$CFG_TEMPLATE")
  else
    source_args=(--from "$IMAGE")
  fi
  log "sandbox create: ${SANDBOX_NAME} (repo ${TOP} -> ${TARGET})"
  if driver_has driver_volumes_prepare; then
    driver_call driver_volumes_prepare
  fi
  if driver_has driver_create_args; then
    mapfile -d '' -t driver_args < <(driver_call driver_create_args)
  fi
  # Write an empty state file before creating the sandbox so oshbx recognizes it as its own.
  save_state "" "" "" || die "cannot write the state file ${STATE}: ${SANDBOX_NAME} is not created"
  synced="$(
    IFS=,
    printf '%s' "${OSHBX_SYNCED[*]}"
  )"
  # Run it via step so that signals trigger create_cut, since the gateway keeps creating after an interrupted --detach.
  step create_cut openshell sandbox create --detach "${source_args[@]}" "${providers[@]}" --policy "$POLICY" \
    "${driver_args[@]}" --name "$SANDBOX_NAME" --annotation "oshbx-repo=$TOP" \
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

# True when the project checkout or an extra checkout holds unsynced work or is unreadable.
holds_work() {
  local st dir sdir rc
  unsynced && return 0
  for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
    [[ -f "$st" ]] || continue
    rc=0
    sdir="$(checkout_target "$st")" || rc=$?
    # An empty state file says the checkout has not received a push yet.
    ((rc != 2)) || continue
    ((rc == 0)) || return 0
    rc=0
    in_checkout "$(state dir "$st")" "$st" "$sdir" unsynced || rc=$?
    ((rc == 1)) || return 0
  done
  return 1
}

recreate_sandbox() {
  local st dir sdir rc
  if [[ ! -f "$STATE" ]]; then
    unknown_sandbox deleted
  elif unsynced; then
    die "${SANDBOX_NAME} holds unsynced work or is unreadable. This command stops before it deletes anything." \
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
      die "${st##*/} has no sandbox directory behind it. This command stops before it deletes anything." \
        "Delete the file to drop what the sandbox holds of that checkout, or pull with the version that wrote it"
    rc=0
    in_checkout "$dir" "$st" "$sdir" unsynced || rc=$?
    if ((rc == 2)); then
      die "the host checkout ${dir} of ${st##*/} has disappeared. This command stops before it deletes anything." \
        "Restore it and run 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop the work"
    fi
    ((rc == 1)) || die "the checkout of ${st##*/} in ${SANDBOX_NAME} holds unsynced work or is unreadable." \
      "This command stops before it deletes anything." \
      "Run 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop the work"
  done
  log "$1: replacing ${SANDBOX_NAME}"
  osx sandbox delete "$SANDBOX_NAME" >/dev/null || return 1
  # Clear SANDBOX_UP so that EXIT does not try to stop the deleted sandbox if create_sandbox fails.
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

# Start a sandbox that is not Ready yet. Returns 2 when the sandbox is missing.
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
  local base_policy="$BASE_DIR/policy.yaml" f line key m t mode any="" add=""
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
    read -r _ t mode <<<"$m"
    [[ "$mode" != ro ]] || add+=" $t"
  done
  [[ -z "$add" ]] || policy_read_only "$add" "$base_policy"
  osx policy lint "$POLICY" ||
    die "the policy assembled for ${SANDBOX_NAME} does not pass 'openshell policy lint', which said so above." \
      "oshbx stops before it creates a sandbox"
}

# Append the targets ($1) of mounts marked ro to the single-line read_only list in $POLICY.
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

# MARKER omits synced checkouts. Instead, the code checks them against the sandbox annotation.
compute_marker() {
  local source_id frag=""
  if [[ -n "$CFG_FROM" ]]; then
    source_id="from:$CFG_FROM"
  elif [[ -n "$CFG_TEMPLATE" ]]; then
    source_id="template:$CFG_TEMPLATE"
  else
    source_id="$(driver_call driver_image_id)"
  fi
  if driver_has driver_marker_fragment; then
    frag="$(driver_call driver_marker_fragment)"
  fi
  MARKER="$LAYOUT $source_id $({
    printf '%s\n' "$frag"
    cat -- "$POLICY" "${PROFILE_FILES[@]}"
  } | sha256sum | cut -c1-12)"
}

preflight() {
  local name has_layers="" got
  resolve_base
  if [[ -z "$CFG_FROM" && -z "$CFG_TEMPLATE" ]]; then
    if ! driver_has driver_image_build; then
      for name in "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"; do
        [[ ! -d "${OSHBX_DIR[$name]}/image" ]] || has_layers=1
      done
      if [[ -n "$has_layers" ]]; then
        die "image layers require a driver plugin that builds images (the plugins/ of the oshbx repository has one)," \
          "or set from= or template= in ${OSHBX_CFG}/config"
      fi
      die "no compute driver plugin is on and config sets neither from= nor template=: put a driver plugin into" \
        "${OSHBX_CFG}/plugins (the plugins/ of the oshbx repository has one), or set from= or template= in" \
        "${OSHBX_CFG}/config"
    fi
    if ! { driver_has driver_image_id && driver_has driver_image_stale && driver_has driver_image_run; }; then
      die "the driver plugin ${OSHBX_DRIVER} builds images but is missing a required image hook" \
        "(driver_image_id, driver_image_stale, driver_image_run)"
    fi
    chain_stages
  fi
  if ((${#OSHBX_MOUNTS[@]})) && ! driver_has driver_volumes_prepare; then
    die "external volume mounts (oshbx_mount) require a driver plugin that supports volumes" \
      "(the plugins/ of the oshbx repository has one)"
  fi
  profiles
  profiles_current ||
    die "run 'oshbx setup': a profile in ${PROFILES_DIR} changed or was added since the last setup, or there was none"
  if [[ -n "${COMPUTE_DRIVER:-}" ]]; then
    got="$(gateway_driver)"
    [[ -z "$got" || "$got" == "$COMPUTE_DRIVER" ]] || die "$(gateway_driver_mismatch "$got")"
  fi
  work_dir
  if driver_has driver_preflight; then
    driver_call driver_preflight
  fi
  assemble_policy
}

reconcile() {
  local marker rc
  preflight
  if [[ -z "$CFG_FROM" && -z "$CFG_TEMPLATE" ]]; then
    driver_call driver_image_build
  fi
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
  driver_has driver_volumes_prepare || return 1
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
  local marker why
  preflight
  if [[ -z "$CFG_FROM" && -z "$CFG_TEMPLATE" ]]; then
    chain_inputs
    if driver_call driver_image_stale; then
      join_refused "the image would be built again: a file of a layer changed since it was built" \
        "or an agent or a plugin with a layer was turned on"
    fi
  fi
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
