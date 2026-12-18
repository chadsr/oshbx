# shellcheck shell=bash

load_plugins() {
  local kind dir
  OSHBX_AGENTS=() OSHBX_PLUGINS=() OSHBX_SANDBOX_SH=()
  for kind in agents plugins; do
    dir="$OSHBX_CFG/$kind"
    [[ -d "$dir" ]] || continue
    while IFS= read -r -d '' dir; do
      load_plugin "$kind" "$dir" "${dir##*/}"
    done < <(find "$dir" -mindepth 1 -maxdepth 1 \( -type d -o -type l \) -print0 | LC_ALL=C sort -z)
  done
}

load_plugin() {
  local kind=$1 dir=$2 name=$3
  [[ ! -L "$dir" || -e "$dir" ]] ||
    die "${kind}/${name} is a link whose target is gone: ${dir} -> $(readlink -- "$dir")." \
      "Restore the directory it points to, or run 'oshbx plugins disable ${name}'"
  [[ -d "$dir" ]] || die "${kind}/${name} is not a directory: ${dir}"
  [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] ||
    die "not a name for a plugin: ${kind}/${name} (a lowercase letter, then lowercase letters, digits and -)"
  [[ "$kind" != agents || " $COMMANDS " != *" $name "* ]] ||
    die "the agent ${name} is named like a command: rename its directory ${dir}" \
      "so that 'oshbx ${name}' stays a command"
  [[ "$kind" != agents || "$name" != sync ]] ||
    die "no agent is called sync: rename its directory ${dir}" \
      "(the lock of a session of it would be the lock of every sync)"
  if [[ "$kind" == agents ]]; then
    [[ -f "$dir/plugin.sh" ]] || die "the agent ${name} has no plugin.sh in ${dir}"
  elif [[ -n "${OSHBX_DIR[$name]+x}" ]]; then
    # Agents load first. A directory here belongs to an agent, which this plugin would replace.
    die "the plugin ${name} in ${dir} has the name of an agent that is on: ${OSHBX_DIR[$name]}"
  elif [[ ! -f "$dir/plugin.sh" && ! -d "$dir/image" && ! -f "$dir/network.yaml" &&
    ! -f "$dir/sandbox.sh" && ! -f "$dir/profile.yaml" ]]; then
    die "the plugin ${name} in ${dir} has no plugin.sh, image/, network.yaml, sandbox.sh or profile.yaml"
  fi
  OSHBX_KIND="${kind%s}"
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR=$dir
  OSHBX_DIR["$name"]=$dir
  if [[ -f "$dir/plugin.sh" ]]; then
    # Run time picks the plugin. Without a directive, shellcheck reads this file as its own source and loops.
    # shellcheck source=/dev/null
    source "$dir/plugin.sh"
  fi
  [[ ! -f "$dir/sandbox.sh" ]] || OSHBX_SANDBOX_SH+=("$dir/sandbox.sh")
  if [[ "$kind" == agents ]]; then
    [[ -n "${OSHBX_AGENT_CMD[$name]+x}" ]] ||
      die "the agent ${name} does not say what a session of it runs in the sandbox:" \
        "its plugin.sh in ${dir} must call oshbx_agent CMD [ARG...]"
    OSHBX_AGENTS+=("$name")
  else
    OSHBX_PLUGINS+=("$name")
  fi
}

# A line for each name of both folders, a name once.
plugin_list() {
  local kind name entry on from
  printf '%-7s %-5s %-24s %s\n' TYPE ON NAME FROM
  for kind in agents plugins; do
    while IFS= read -r name; do
      entry="$OSHBX_CFG/$kind/$name"
      if [[ -d "$entry" || -L "$entry" ]]; then
        on=on
        from="$entry"
        # The readlink -f of BSD needs a target that exists.
        [[ -e "$entry" && "$(readlink -f -- "$entry")" == "$(readlink -f -- "$OSHBX_ROOT/$kind/$name")" ]] &&
          from=bundled
      else
        on=off from=bundled
      fi
      printf '%-7s %-5s %-24s %s\n' "${kind%s}" "$on" "$name" "$from"
    done < <(
      for entry in "$OSHBX_ROOT/$kind"/* "$OSHBX_CFG/$kind"/*; do
        [[ -d "$entry" || -L "$entry" ]] || continue
        printf '%s\n' "${entry##*/}"
      done | LC_ALL=C sort -u
    )
  done
}

# An agent when bundled there or in that folder, else a plugin.
plugin_kind() {
  local name=$1
  if [[ -d "$OSHBX_ROOT/agents/$name" || -d "$OSHBX_CFG/agents/$name" || -L "$OSHBX_CFG/agents/$name" ]]; then
    echo agents
  else
    echo plugins
  fi
}

plugin_name_ok() {
  [[ "$1" =~ ^[a-z][a-z0-9-]*$ ]] ||
    die "not a name for an agent or a plugin: ${1} (a lowercase letter, then lowercase letters, digits and -)"
}

enable_plugins() {
  local name kind entry
  # Check the names before the first link.
  for name in "$@"; do
    plugin_name_ok "$name"
    kind="$(plugin_kind "$name")"
    entry="$OSHBX_CFG/$kind/$name"
    [[ ! -L "$entry" || -e "$entry" ]] ||
      die "${kind}/${name} is a link whose target is gone: run 'oshbx plugins disable ${name}' first"
    [[ ! -e "$entry" || -d "$entry" ]] ||
      die "${kind}/${name} is not a directory: oshbx leaves it (remove it with: rm -- ${entry})"
    [[ -d "$OSHBX_ROOT/$kind/$name" || -e "$entry" ]] ||
      die "no bundled agent or plugin is called ${name} (oshbx plugins lists them)"
  done
  for name in "$@"; do
    kind="$(plugin_kind "$name")"
    entry="$OSHBX_CFG/$kind/$name"
    if [[ -d "$entry" ]]; then
      log "${name} is on already"
    else
      mkdir -p -- "$OSHBX_CFG/$kind"
      ln -s -- "$OSHBX_ROOT/$kind/$name" "$entry"
      log "enabled ${name}"
    fi
  done
}

disable_plugins() {
  local name kind entry
  # Check the names before the first link goes.
  for name in "$@"; do
    plugin_name_ok "$name"
    kind="$(plugin_kind "$name")"
    entry="$OSHBX_CFG/$kind/$name"
    [[ ! -d "$entry" || -L "$entry" ]] ||
      die "${kind}/${name} is a directory, not a link: oshbx leaves it (remove it with: rm -r -- ${entry})"
  done
  for name in "$@"; do
    kind="$(plugin_kind "$name")"
    entry="$OSHBX_CFG/$kind/$name"
    if [[ -L "$entry" ]]; then
      rm -- "$entry"
      log "disabled ${name}"
    else
      log "${name} is off already"
    fi
  done
}

oshbx_agent() {
  [[ "$OSHBX_KIND" == agent ]] ||
    die "the plugin ${OSHBX_PLUGIN} calls oshbx_agent: only an agent says what its session runs in the sandbox"
  ((${#})) || die "oshbx_agent: the command the session of ${OSHBX_PLUGIN} runs is missing"
  [[ -z "${OSHBX_AGENT_CMD[$OSHBX_PLUGIN]+x}" ]] ||
    die "the agent ${OSHBX_PLUGIN} says twice what its session runs in the sandbox: call oshbx_agent once"
  OSHBX_AGENT_CMD["$OSHBX_PLUGIN"]="$(join_words "$@")"
}

oshbx_driver() {
  [[ "$OSHBX_KIND" == plugin ]] ||
    die "the agent ${OSHBX_PLUGIN} calls oshbx_driver: only a plugin can provide a compute driver"
  [[ -z "$OSHBX_DRIVER" ]] ||
    die "two driver plugins are on: ${OSHBX_DRIVER} and ${OSHBX_PLUGIN} both call oshbx_driver" \
      "(turn one off: run 'oshbx plugins disable NAME')"
  OSHBX_DRIVER="$OSHBX_PLUGIN"
  [[ -n "${1:-}" ]] || return 0
  [[ "$1" =~ ^[a-z][a-z0-9-]*$ ]] ||
    die "oshbx_driver: not a name for a compute driver: '${1}'" \
      "(a lowercase letter, then lowercase letters, digits and -)"
  # shellcheck disable=SC2034  # read by the hooks of lib/oshbx/compute_driver.sh
  COMPUTE_DRIVER="$1"
  # A hook that plugin.sh defines after this replaces the one bound here.
  for hook in "${COMPUTE_DRIVER_HOOKS[@]}"; do
    [[ "$(type -t "${OSHBX_PLUGIN//-/_}_driver_$hook")" != function ]] || continue
    eval "${OSHBX_PLUGIN//-/_}_driver_$hook() { compute_driver_$hook \"\$@\"; }"
  done
}

driver_has() {
  [[ -n "$OSHBX_DRIVER" && "$(type -t "${OSHBX_DRIVER//-/_}_$1")" == function ]]
}

driver_call() {
  local fn="${OSHBX_DRIVER//-/_}_$1"
  shift
  OSHBX_PLUGIN="$OSHBX_DRIVER"
  OSHBX_PLUGIN_DIR="${OSHBX_DIR[$OSHBX_DRIVER]}"
  "$fn" "$@"
}
# Reject the characters that break mount JSON.
# The pattern stays in a variable because quotes inside [[ ]] break parsing.
dir_ok() {
  local re=$'^/[^[:space:]"\'[:cntrl:]]+$'
  [[ "$1" =~ $re ]]
}
name_ok() { [[ "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]; }

oshbx_mount() {
  local m
  [[ (${#} == 2 || (${#} == 3 && "${3:-}" == ro)) ]] || die "usage: oshbx_mount VOLUME DIR [ro]"
  name_ok "$1" || die "oshbx_mount: not a name for a volume: '${1}'" \
    "(a letter or digit, then letters, digits, . _ and -)"
  dir_ok "$2" ||
    die "oshbx_mount: not a directory a volume can go at: '${2}' (an absolute path without blanks or quotes)"
  for m in "${OSHBX_MOUNTS[@]}"; do
    [[ "${m#* }" != "$2 "* ]] ||
      die "oshbx_mount: ${2} is mounted already: ${OSHBX_MOUNT_BY[$2]} and ${OSHBX_PLUGIN} both mount a volume there"
  done
  OSHBX_MOUNTS+=("$1 $2 ${3:-rw}")
  OSHBX_MOUNT_BY["$2"]=$OSHBX_PLUGIN
}
persist_add() {
  local p
  ((${#} == 2)) || die "usage: oshbx_persist DIR SUFFIX"
  name_ok "$2" || die "oshbx_persist: not a name for a volume suffix: '${2}'" \
    "(a letter or digit, then letters, digits, . _ and -)"
  dir_ok "$1" ||
    die "oshbx_persist: not a directory a volume can go at: '${1}' (an absolute path without blanks or quotes)"
  for p in "${OSHBX_PERSIST[@]}"; do
    [[ "$p" != "$2 $1" && "$p" != *" $1" && "$p" != "$2 "* ]] || {
      [[ -z "${OSHBX_PERSIST_BY[$1]+x}" ]] ||
        die "oshbx_persist: ${1} is persisted already: ${OSHBX_PERSIST_BY[$1]} and ${OSHBX_PLUGIN} both declare it"
      die "oshbx_persist: the volume suffix ${2} is taken: ${OSHBX_SUFFIX_BY[$2]} and ${OSHBX_PLUGIN} both use it"
    }
  done
  OSHBX_PERSIST+=("$2 $1")
  OSHBX_PERSIST_BY["$1"]=$OSHBX_PLUGIN
  OSHBX_SUFFIX_BY["$2"]=$OSHBX_PLUGIN
}
oshbx_persist() {
  [[ "${2:-}" != checkout && "${2:-}" != checkout.* ]] ||
    die "oshbx_persist: the suffix '${2}' is reserved: oshbx uses checkout and checkout.* for the volumes of the" \
      "directories it syncs"
  persist_add "$@"
}
is_synced() { [[ "$1" == checkout\ * || "$1" == checkout.*\ * ]]; }

oshbx_runs() {
  local cmd="${1:-$OSHBX_PLUGIN}" prev_plugin="${OSHBX_PLUGIN:-}" prev_dir="${OSHBX_PLUGIN_DIR:-}"
  driver_has driver_image_run || die "oshbx_runs: the active driver cannot run image checks"
  if ! driver_call driver_image_run "$cmd" --version >/dev/null; then
    OSHBX_PLUGIN="$prev_plugin"
    OSHBX_PLUGIN_DIR="$prev_dir"
    image_check_failed "${cmd} --version does not run in ${IMAGE}, with no network"
  fi
  OSHBX_PLUGIN="$prev_plugin"
  OSHBX_PLUGIN_DIR="$prev_dir"
}
# Copy host dir $1, or named entries ${@:4}, into sandbox $3/$2, following symlinks.
oshbx_copy_in() {
  local src=$1 name=$2 dest=$3 entry
  [[ -d "$src" ]] || return 0
  work_dir
  rm -rf -- "$WORK/copy-in" && mkdir -p -- "$WORK/copy-in/$name" || return 1
  if ((${#} > 3)); then
    for entry in "${@:4}"; do
      [[ -e "$src/$entry" ]] || continue
      cp_follow "$src" "$entry" "$WORK/copy-in/$name" || return 1
    done
  else
    cp_follow "$src" . "$WORK/copy-in/$name" || return 1
  fi
  [[ -n "$(find "$WORK/copy-in/$name" -type f -print -quit)" ]] || return 0
  sx -- mkdir -p "$dest" && up "$WORK/copy-in/$name" "$dest" --no-git-ignore
}

# Fragments do nothing but define functions. sandbox.sh enables set -e and dispatches.
sandbox_text() { cat "${OSHBX_SANDBOX_SH[@]}" "$SANDBOX_LIB"; }

# Call sites must not run inside if/|| so a failing hook aborts under set -e.
run_hook() {
  local hook=$1 name fn
  shift
  ((${#})) || set -- "${OSHBX_AGENTS[@]}" "${OSHBX_PLUGINS[@]}"
  for name in "$@"; do
    fn="${name//-/_}_$hook"
    [[ "$(type -t "$fn")" == function ]] || continue
    OSHBX_PLUGIN=$name
    OSHBX_PLUGIN_DIR="${OSHBX_DIR[$name]}"
    "$fn"
  done
}

# Runs in a subshell, with set -e off when captured, so hooks return status instead of calling die.
capture_hook() (
  local name=$1
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR="${OSHBX_DIR[$name]}"
  "${name//-/_}_$2" "${@:3}"
)

join_words() {
  local IFS=$'\n'
  printf '%s' "$*"
}
