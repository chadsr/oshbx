# shellcheck shell=bash

# Copy $2 from $1 into $3, follow links and skip the dangling ones, because cp -rL stops on them.
# Run one cp per directory, because only GNU cp can create parent directories.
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
  # oshbx builds a base of the configuration folder only when base= names it.
  if [[ -n "$CFG_BASE" && -L "$user_base" && ! -e "$user_base" ]]; then
    die "bases/${BASE} is a link whose target is gone: ${user_base} -> $(readlink -- "$user_base")." \
      "Restore the directory it points to, or remove the link"
  fi
  if [[ -n "$CFG_BASE" && -d "$user_base" ]]; then
    BASE_DIR="$user_base"
  elif [[ -d "$OSHBX_ROOT/bases/$BASE" ]]; then
    BASE_DIR="$OSHBX_ROOT/bases/$BASE"
  else
    die "the base ${BASE} is not in ${OSHBX_CFG}/bases or ${OSHBX_ROOT}/bases: the bases there are$(bases_there)." \
      "Copy one into ${OSHBX_CFG}/bases, or set base= in ${OSHBX_CFG}/config to one of them"
  fi
  base_dropins_check
}

# Add the layer in directory $1 to the chain, with a stage named after its directory.
chain_layer() {
  local name="${1%/*}"
  [[ -d "$1" ]] || return 0
  [[ -f "$1/Dockerfile" ]] ||
    die "the layer of ${name##*/} has no Dockerfile: $1/Dockerfile (add one, or remove the image directory)"
  CHAIN+=("layer/${name##*/}") CHAIN_DIRS+=("$1")
}

chain_stages() {
  local name
  resolve_base
  [[ -f "$BASE_DIR/Dockerfile" ]] || die "the base ${BASE} has no Dockerfile: ${BASE_DIR}/Dockerfile"
  CHAIN=("base/$BASE") CHAIN_DIRS=("$BASE_DIR")
  chain_layer "$OSHBX_CFG/bases/$BASE.d/image"
  for name in "${OSHBX_PLUGINS[@]}"; do
    chain_layer "${OSHBX_DIR[$name]}/image"
    chain_layer "$OSHBX_CFG/plugins/$name.d/image"
  done
}

# Print the bases that oshbx can build on, in the configuration folder and bundled. A drop-in directory isn't a base.
bases_there() {
  local d name there=""
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    there+=" ${name}"
  done < <(
    for d in "$OSHBX_CFG"/bases/* "$OSHBX_ROOT"/bases/*; do
      [[ -d "$d" && "$d" != *.d ]] || continue
      printf '%s\n' "${d##*/}"
    done | LC_ALL=C sort -u
  )
  [[ -n "$there" ]] && printf '%s' "$there" || printf ' none'
}

# Stop unless each drop-in of the base's drop-in directory is a *.yaml file or the image directory.
base_dropins_check() {
  local f p
  local -a drops=()
  mapfile -t drops < <(dropins_of "$OSHBX_CFG/bases/$BASE.d" all)
  for f in "${drops[@]}"; do
    p="$OSHBX_CFG/bases/$BASE.d/$f"
    [[ "$f" != image || ! -d "$p" ]] || continue
    case "$f" in *.yaml) [[ -f "$p" ]] && continue ;; esac
    die "the base ${BASE}: ${p} is no drop-in: a drop-in of the base is a regular file that ends in .yaml," \
      "or a directory image (rename it to end in .yaml, or remove it)"
  done
}

stage_hash() {
  {
    printf '%s\n' "$2"
    # sha256sum can be a function of the entry point, and find -exec can't run a function.
    (cd -- "$1" && find -L . -type f -print0 | while IFS= read -r -d '' f; do sha256sum "$f" || exit; done) |
      LC_ALL=C sort | sha256sum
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
        "make them readable, or remove the layer"
    printf '%s %s\n' "${CHAIN[$i]}" "${CHAIN_HASHES[$i]}" >>"$WORK/inputs"
  done
  # chain_inputs hashes the instruction lines too, because a layer writes them. A changed line builds a new image.
  printf 'instructions %s\n' "$(instructions_file | sha256sum | cut -c1-12)" >>"$WORK/inputs"
  # shellcheck disable=SC2034  # read by driver plugins and image_built hooks
  INPUTS="$(sha256sum <"$WORK/inputs" | cut -c1-12)"
}

# Run the checks in one container of the final image: git, and then the check_image command of each conf with the
# version flag. A command that fails prints why, and oshbx stops with its message.
check_image() {
  local cmd script="" out rc=0
  log "image check: ${IMAGE}"
  for cmd in git "${OSHBX_CHECK_IMAGE[@]#*$'\t'}"; do
    script+="${script:+; }${cmd} --version >/dev/null || { echo \"oshbx: ${cmd} --version does not run\" >&2; exit 1; }"
  done
  out="$(driver_call driver_image_run sh -c "$script" 2>&1)" || rc=$?
  if ((rc)); then
    grep -v '^oshbx: .* --version does not run$' <<<"$out" >&2 || true
    cmd="$(sed -n 's/^oshbx: \(.* --version\) does not run$/\1/p' <<<"$out" | head -n 1)"
    image_check_failed "${cmd:-git --version} does not run in ${IMAGE}, with no network"
  fi
  run_hook image_built
}

image_check_failed() {
  die "$*. The tag is removed, and the next oshbx builds the image again"
}

create_sandbox() {
  local -a providers=() source_args=() driver_args=() mounting=()
  local profile id synced verb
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
  # Write an empty state file before the sandbox is created, so that oshbx recognizes it as its own.
  save_state "" "" "" || die "cannot write the state file ${STATE}: ${SANDBOX_NAME} is not created"
  synced="$(
    IFS=,
    printf '%s' "${OSHBX_SYNCED[*]}"
  )"
  # Run it through step, so that a signal runs create_cut. The gateway continues to create after an interrupted detach.
  step create_cut openshell sandbox create --detach "${source_args[@]}" "${providers[@]}" --policy "$POLICY" \
    "${driver_args[@]}" --name "$SANDBOX_NAME" --annotation "oshbx-repo=$TOP" \
    --annotation "oshbx-sync=$synced" || {
      # The gateway takes the configuration of a driver only if its owner says so.
      mapfile -t mounting < <(printf '%s\n' "${OSHBX_MOUNT_BY[@]}" | LC_ALL=C sort -u)
      if ((${#mounting[@]})); then
        verb=mount
        ((${#mounting[@]} == 1)) || verb=mounts
        echo "NOTE: $(and_words "${mounting[@]}") ${verb} a volume, and that needs allow_driver_config = true in the" \
          "configuration of the OpenShell gateway. Allow it there, or turn the plugin that mounts off:" \
          "oshbx plugins disable ${mounting[*]}" >&2
      fi
      GONE=sandbox
      return 1
    }
  SANDBOX_UP=1
  # Write the marker after the state is in. A sandbox that was cut short before then is replaced at its next start.
  state_restore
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

# Return 0 when the checkout has a new tree or head since the last sync, a stash, or an unmerged branch.
# Print the stashes and branches for the caller to put in UNSYNCED: in_checkout runs in a subshell.
unsynced() {
  local have
  [[ -n "$(state base_tree)" ]] || return 1
  have="$(rsh unsynced "$TARGET" 2>/dev/null)" || return 0
  tail -n +3 <<<"$have"
  [[ "$have" != "$(state base_tree)"$'\n'"$(state host_head)" ]]
}

# Print the end of a message that keeps a sandbox: what it contains that 'oshbx pull' doesn't bring back.
unsynced_note() {
  [[ -n "${UNSYNCED:-}" ]] || return 0
  echo " A stash or a branch not merged, which 'oshbx pull' doesn't bring: ${UNSYNCED//$'\n'/; }"
}

# Return 0 when the project checkout or an extra checkout has unsynced work or can't be read.
holds_work() {
  local st dir sdir rc
  UNSYNCED="$(unsynced)" && return 0
  for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
    [[ -f "$st" ]] || continue
    rc=0
    sdir="$(checkout_target "$st")" || rc=$?
    # An empty state file says the checkout hasn't received a push yet.
    ((rc != 2)) || continue
    ((rc == 0)) || return 0
    rc=0
    UNSYNCED="$(in_checkout "$(state dir "$st")" "$st" "$sdir" unsynced)" || rc=$?
    ((rc == 1)) || return 0
  done
  return 1
}

recreate_sandbox() {
  local st dir sdir rc
  if [[ ! -f "$STATE" ]]; then
    unknown_sandbox deleted
  elif UNSYNCED="$(unsynced)"; then
    # A pull also starts the sandbox, and then it can't help when a sandbox doesn't start.
    [[ "$1" != "sandbox does not start" ]] ||
      die "${SANDBOX_NAME} does not start: its work can't be read and nothing was deleted." \
        "Run 'oshbx diagnose' for why it doesn't start, or 'oshbx discard ${TOP}' to drop its work"
    die "${SANDBOX_NAME} holds unsynced work or is unreadable: nothing was deleted." \
      "Run 'oshbx pull ${TOP}', or 'oshbx discard ${TOP}' to drop it.$(unsynced_note)"
  fi
  # Check all the extra checkouts too, including the ones that plugins no longer declare.
  for st in "$STATE_DIR/$SANDBOX_NAME."*.env; do
    [[ -f "$st" ]] || continue
    dir="$(state dir "$st")"
    rc=0
    sdir="$(checkout_target "$st")" || rc=$?
    ((rc != 2)) || continue
    ((rc == 0)) ||
      die "${st##*/} has no sandbox directory: nothing was deleted." \
        "Delete the file to drop what the sandbox holds of that checkout, or pull with the version that wrote it"
    rc=0
    UNSYNCED="$(in_checkout "$dir" "$st" "$sdir" unsynced)" || rc=$?
    if ((rc == 2)); then
      die "the host checkout ${dir} of ${st##*/} has disappeared: nothing was deleted." \
        "Restore it and run 'oshbx pull ${TOP}', or run 'oshbx discard ${TOP}' to drop the work"
    fi
    ((rc == 1)) || die "the checkout of ${st##*/} in ${SANDBOX_NAME} holds unsynced work or is unreadable:" \
      "nothing was deleted. Run 'oshbx pull ${TOP}', or 'oshbx discard ${TOP}' to drop the work.$(unsynced_note)"
  done
  log "$1: replacing ${SANDBOX_NAME}"
  osx sandbox delete "$SANDBOX_NAME" >/dev/null || return 1
  # Clear SANDBOX_UP: when create_sandbox fails, EXIT must not stop the sandbox that was deleted.
  SANDBOX_UP=""
  rm -f -- "$STATE_DIR/$SANDBOX_NAME."*.env
  create_sandbox
}

# Print the sandbox info. Return 2 when it is not found and 1 when it can't be read.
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
  # This run started nothing. Check that the sandbox still exists before oshbx stops it.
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

# List what runs in the sessions on this sandbox, without the session of lock $1.
running_harnesses() {
  local lock harness
  local -A seen=()
  [[ -d "$STATE_DIR" ]] || return 0
  for lock in "$STATE_DIR/$SANDBOX_NAME."*.lock; do
    [[ -f "$lock" && "$lock" != "$STATE_DIR/$SANDBOX_NAME.sync.lock" ]] || continue
    [[ -z "${1:-}" || "$lock" != "$1" ]] || continue
    lock_held "$lock" || continue
    harness="${lock##*/}"
    harness="${harness#"$SANDBOX_NAME."}"
    harness="${harness%.lock}"
    harness="${harness%%.*}"
    [[ -z "${seen[$harness]+x}" ]] || continue
    seen["$harness"]=1
    printf '%s\n' "$harness"
  done
  return 0
}

lock_held() { (
  { exec 9<"$1"; } 2>/dev/null || exit 1
  ! flock -s -n 9
); }
harness_runs() {
  local lock
  for lock in "$STATE_DIR/$SANDBOX_NAME.$1.lock" "$STATE_DIR/$SANDBOX_NAME.$1."*.lock; do
    [[ -f "$lock" ]] && lock_held "$lock" && return 0
  done
  return 1
}
session_runs() { [[ -n "$(running_harnesses)" ]]; }
others_run() { [[ -n "$(running_harnesses "$SESSION_LOCK")" ]]; }

# OpenShell 0.1.14 doesn't remake $XDG_RUNTIME_DIR/os-s/s/<id> at a start. Remove this when a release does.
sandbox_runtime_dir() {
  local rt="${XDG_RUNTIME_DIR:-}/os-s" id
  [[ -d "$rt" ]] || return 0
  id="$(awk '/Id:/{print $2; exit}' <<<"$1")"
  [[ "$id" =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]] || return 0
  [[ -d "$rt/s/$id" ]] || { mkdir -p -- "$rt/s" && mkdir -m 0711 -- "$rt/s/$id"; } 2>/dev/null || true
}

# Start a sandbox unless it is Ready. Return 2 when it is missing.
start_sandbox() {
  local info out phase
  info="$(sandbox_info)" || return $?
  SANDBOX_UP=1
  phase="$(awk '/Phase:/{print $NF; exit}' <<<"$info")"
  [[ "$phase" == Ready ]] && return 0
  # OpenShell needs a stop first. A sandbox in Error can't start again.
  [[ "$phase" != Error ]] || stop_sandbox
  sandbox_runtime_dir "$info"
  log "sandbox start: ${SANDBOX_NAME}"
  if ! out="$(osx sandbox start "$SANDBOX_NAME" 2>&1)"; then
    echo "ERROR: sandbox ${SANDBOX_NAME} does not start" >&2
    [[ -n "$out" ]] && echo "$out" >&2
    return 1
  fi
}

# Print the drop-in rules of the base, and then the network.yaml of each plugin and its *.yaml drop-ins.
network_fragments() {
  local name f
  while IFS= read -r f; do printf '%s\n' "$OSHBX_CFG/bases/$BASE.d/$f"; done \
    < <(dropins_of "$OSHBX_CFG/bases/$BASE.d" yaml)
  for name in "${OSHBX_PLUGINS[@]}"; do
    if [[ -z "${OSHBX_NETWORK_RESET[$name]+x}" && -f "${OSHBX_DIR[$name]}/network.yaml" ]]; then
      printf '%s\n' "${OSHBX_DIR[$name]}/network.yaml"
    fi
    while IFS= read -r f; do printf '%s\n' "$OSHBX_CFG/plugins/$name.d/$f"; done < <(plugin_dropins "$name" yaml)
  done
}

# Print the instruct lines of each plugin that is on, each under a heading with its name, or nothing.
instructions_file() {
  local e name text last=""
  for e in "${OSHBX_INSTRUCT[@]}"; do
    name=${e%%$'\t'*}
    text=${e#*$'\t'}
    if [[ "$name" != "$last" ]]; then
      [[ -z "$last" ]] || printf '\n'
      printf '## %s\n\n' "$name"
      last=$name
    fi
    printf '%s\n' "$text"
  done
  [[ -z "$last" ]] || printf '\n'
}

# Only the layer of a plugin that starts sessions writes the instruction lines. Say so when oshbx builds none.
instructions_warn() {
  local name e layer="" skipped="" harness="" first="" names="" where=""
  ((${#OSHBX_INSTRUCT[@]})) || return 0
  for name in "${OSHBX_PLUGINS[@]}"; do
    if [[ -d "${OSHBX_DIR[$name]}/image" && -n "${OSHBX_HARNESS_CMD[$name]+x}" ]]; then layer=$name; fi
    for e in "${OSHBX_INSTRUCT[@]}"; do
      if [[ "${e%%$'\t'*}" == "$name" ]]; then
        # Once per plugin, whatever the number of its lines.
        names="${names:+$names, }$name"
        [[ -n "$first" ]] || first=$name
        break
      fi
    done
  done
  [[ -z "$layer" ]] || return 0
  if [[ -n "$CFG_FROM" ]]; then
    skipped="from=${CFG_FROM} skips the image chain"
  elif [[ -n "$CFG_TEMPLATE" ]]; then
    skipped="template=${CFG_TEMPLATE} skips the image chain"
  else
    skipped="no harness that is on brings an image/ directory, so no layer is built"
  fi
  harness="$(pick harness 2>/dev/null || true)"
  where="give a harness an image/ directory"
  [[ -z "$harness" ]] ||
    where="put them into the file of ${harness} on the host instead ($(harness_host_file "$harness"))"
  echo "WARNING: the instruct lines of ${names} reach no agent: ${skipped}." \
    "To reach the agent, ${where}, or end them with a drop-in of each plugin that holds the lines, with" \
    "instruct alone (${first}.d/10-no-instruct.conf)" >&2
}
# The entries of a fragment start at column 0, and oshbx indents them. Before, they started after two spaces.
fragment_check() {
  local f=$1 n=0 entry=0 line
  while IFS= read -r line || [[ -n "$line" ]]; do
    ((n += 1))
    [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
    if [[ "$line" == [[:space:]]* ]]; then
      [[ "$entry" == 1 ]] || die "${f}:${n}: indented: ${line}" "Take the two leading spaces off each line"
    elif [[ "$line" =~ ^[a-z0-9_-]+: ]]; then
      entry=1
    else
      die "${f}:${n}: a line at column 0 that is no entry key: ${line}" "Each entry starts at column 0, as mine_api:"
    fi
  done <"$f"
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
      "Move its rules into the network.yaml of a plugin"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    any=x
    ! grep -q '^network_middlewares:' "$f" || die "${f} declares network middlewares, which a fragment cannot do." \
      "Take its network_middlewares line out"
    fragment_check "$f"
    # Refuse a policy key that two fragments define. Check it before their YAML is merged.
    while IFS= read -r line; do
      [[ "$line" =~ ^([a-z0-9_-]+): ]] || continue
      key="${BASH_REMATCH[1]}"
      [[ -z "${seen[$key]+x}" ]] || die "the key ${key} is in two network fragments: ${seen[$key]} and ${f}." \
        "Rename it in one of them"
      seen["$key"]="$f"
    done <"$f"
    # The one YAML parser on every host runs on the fragment alone: a failure gives this file.
    {
      printf 'version: 1\nnetwork_policies:\n'
      sed 's/^./  &/' "$f"
    } >"$WORK/fragment.yaml"
    # The lint prints two lines on stdout when it passes.
    osx policy lint "$WORK/fragment.yaml" >/dev/null || die "${f} does not pass 'openshell policy lint'"
  done < <(network_fragments)
  {
    cat -- "$base_policy"
    [[ -z "$any" ]] || {
      printf 'network_policies:\n'
      while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        sed 's/^./  &/' "$f"
      done < <(network_fragments)
    }
  } >"$POLICY"
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r _ t mode <<<"$m"
    [[ "$mode" != ro ]] || add+=" $t"
  done
  [[ -z "$add" ]] || policy_read_only "$add" "$base_policy"
  osx policy lint "$POLICY" >/dev/null ||
    die "the assembled policy does not pass 'openshell policy lint'"
}

# Append the targets ($1) of mounts marked ro to the single-line read_only list in $POLICY.
policy_read_only() {
  grep -q -E '^[[:space:]]*read_only:[[:space:]]*\[[^]]*\][[:space:]]*(#.*)?$' "$POLICY" ||
    die "${2} must write read_only as a list on one line: a volume is mounted read-only," \
      "and oshbx adds its target to that list"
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

# MARKER leaves the synced checkouts out: one that appears is a plain directory, and then the sandbox is kept.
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
  local name has_layers="" got stale
  local -a mounting=()
  resolve_base
  instructions_warn
  if [[ -z "$CFG_FROM" && -z "$CFG_TEMPLATE" ]]; then
    if ! driver_has driver_image_build; then
      [[ ! -d "$OSHBX_CFG/bases/$BASE.d/image" ]] || has_layers=1
      for name in "${OSHBX_PLUGINS[@]}"; do
        [[ ! -d "${OSHBX_DIR[$name]}/image" && ! -d "$OSHBX_CFG/plugins/$name.d/image" ]] || has_layers=1
      done
      if [[ -n "$has_layers" ]]; then
        die "image layers require a driver plugin that builds images: run 'oshbx plugins enable $(driver_hint)'," \
          "or set from= or template= in ${OSHBX_CFG}/config"
      fi
      die "no compute driver plugin is on and config sets neither from= nor template=;" \
        "run 'oshbx plugins enable $(driver_hint)', or set from= or template= in ${OSHBX_CFG}/config"
    fi
    if ! { driver_has driver_image_id && driver_has driver_image_stale && driver_has driver_image_run; }; then
      die "the driver plugin ${OSHBX_DRIVER} builds images but is missing a required image hook" \
        "(driver_image_id, driver_image_stale, driver_image_run)"
    fi
    chain_stages
  fi
  if ((${#OSHBX_MOUNTS[@]})) && ! driver_has driver_volumes_prepare; then
    mapfile -t mounting < <(printf '%s\n' "${OSHBX_MOUNT_BY[@]}" | LC_ALL=C sort -u)
    die "the mount lines of $(and_words "${mounting[@]}") require a driver plugin that supports volumes:" \
      "run 'oshbx plugins enable $(driver_hint)', or 'oshbx plugins disable ${mounting[0]}' to turn a plugin" \
      "that mounts off"
  fi
  profiles
  if ! profiles_current; then
    if [[ -s "$STATE_DIR/profiles.sha256" ]]; then
      stale="$(profiles_stale | paste -sd' ' -)"
      die "run 'oshbx setup': a profile changed or was added since the last setup:" \
        "${stale:-the set of profiles changed}"
    fi
    die "run 'oshbx setup': the profiles were never set up on this machine"
  fi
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
    [[ -z "$STATE_SAVE_FAILED" ]] ||
      die "not replacing ${SANDBOX_NAME}: the save of what the plugins persist failed, and the sandbox holds the" \
        "only copy. Fix what the warning above names, then run oshbx again"
    recreate_sandbox "sandbox $why"
  fi
}

replacement_reason() {
  [[ "$1" == "$MARKER" ]] || echo "layout, image, mount or policy changed"
}

# Refuse to join when the image or the sandbox needs a rebuild or a replacement.
join_check() {
  local marker why
  preflight
  if [[ -z "$CFG_FROM" && -z "$CFG_TEMPLATE" ]]; then
    chain_inputs
    if driver_call driver_image_stale; then
      join_refused "the image would be built again: a file of a layer changed, or a plugin" \
        "with a layer was turned on"
    fi
  fi
  compute_marker
  marker="$(rsh marker-read)" || die "cannot read the layout marker of ${SANDBOX_NAME} (is it running?)"
  why="$(replacement_reason "$marker")"
  [[ -z "$why" ]] || join_refused "the sandbox would be replaced: $why"
}

join_refused() {
  local who
  who="$(running_harnesses "$SESSION_LOCK" | paste -sd' ' -)"
  die "not joining: $*, and a session of ${who} runs on ${SANDBOX_NAME}. A session that joins never rebuilds the" \
    "image nor replaces the sandbox. End that session, then start yours again"
}
