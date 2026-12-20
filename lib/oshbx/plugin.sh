# shellcheck shell=bash

load_plugins() {
  local name
  OSHBX_PLUGINS=() OSHBX_NO_HARNESS=() OSHBX_SANDBOX_SH=()
  while IFS= read -r name; do load_plugin "$name"; done < <(plugins_enabled)
}

# Print the plugin names in config, sorted and unique. Run it after read_defaults.
plugins_enabled() {
  local LC_ALL=C
  ((${#CFG_PLUGINS[@]})) || return 0
  printf '%s\n' "${CFG_PLUGINS[@]}" | LC_ALL=C sort -u
}

# True when config names the plugin. Run it after read_defaults.
is_on() { [[ "$1" && " ${CFG_PLUGINS[*]} " == *" $1 "* ]]; }

# Print the directory that loads for plugin $1: the user's copy, or else the bundled one.
plugin_dir() {
  local dir="$OSHBX_CFG/plugins/$1"
  [[ -d "$dir" ]] || dir="$OSHBX_ROOT/plugins/$1"
  echo "$dir"
}

# Load plugin $1 from the configuration folder when it is there, and else the bundled one.
load_plugin() {
  local name=$1 dir="$OSHBX_CFG/plugins/$1" group
  plugin_name_ok "$name"
  if [[ -L "$dir" && ! -e "$dir" ]]; then
    die "plugins/${name} is a link whose target is gone: ${dir} -> $(readlink -- "$dir")." \
      "Restore the directory it points to, or remove the link"
  fi
  [[ ! -e "$dir" || -d "$dir" ]] || die "plugins/${name} is not a directory: ${dir}"
  if [[ ! -d "$dir" ]]; then
    dir="$OSHBX_ROOT/plugins/$name"
    [[ -d "$dir" ]] ||
      die "plugins/${name} is on in config, and no directory of that name is in ${OSHBX_CFG}/plugins or bundled." \
        "Run 'oshbx plugins disable ${name}'"
  fi
  if [[ "$name" == harness || "$name" == credential ]]; then
    die "the plugin ${name} is named as a group: rename its directory ${dir}" \
      "(harness and credential are words of 'oshbx plugins')"
  fi
  group="$(plugin_group "$dir")"
  if [[ "$group" == harness && " $COMMANDS " == *" $name "* ]]; then
    die "the plugin ${name} is named like a command: rename its directory ${dir}" \
      "so that 'oshbx ${name}' stays a command"
  fi
  if [[ "$group" == harness && "$name" == sync ]]; then
    die "no plugin is called sync: rename its directory ${dir}" \
      "(the lock of a session of it would be the lock of every sync)"
  fi
  [[ -f "$dir/plugin.sh" || -d "$dir/image" || -f "$dir/network.yaml" || -f "$dir/sandbox.sh" ||
    -f "$dir/profile.yaml" ]] ||
    die "the plugin ${name} in ${dir} has no plugin.sh, image/, network.yaml, sandbox.sh or profile.yaml"
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR=$dir
  OSHBX_DIR["$name"]=$dir
  OSHBX_PLUGIN_GROUP["$name"]=$group
  if [[ -f "$dir/plugin.sh" ]]; then
    # Without the directive below, shellcheck cannot know the file and loops on this source.
    # shellcheck source=/dev/null
    source "$dir/plugin.sh"
  fi
  [[ ! -f "$dir/sandbox.sh" ]] || OSHBX_SANDBOX_SH+=("$dir/sandbox.sh")
  OSHBX_PLUGINS+=("$name")
  if [[ "$group" == harness ]]; then
    [[ -n "${OSHBX_HARNESS_CMD[$name]+x}" ]] ||
      die "the harness ${name} does not say what a session of it runs in the sandbox:" \
        "its plugin.sh in ${dir} must call oshbx_harness CMD [ARG...]"
  else
    OSHBX_NO_HARNESS+=("$name")
  fi
}

# Read with grep, not by sourcing: oshbx lists plugins even when one fails to load.
plugin_group() {
  local dir=$1 name=${1##*/}
  [[ -f "$dir/plugin.sh" ]] || {
    echo -; return
  }
  if grep -qE '^[[:space:]]*oshbx_harness([^[:alnum:]_]|$)' "$dir/plugin.sh"; then
    echo harness
  elif grep -qE "^[[:space:]]*${name//-/_}_credential[[:space:]]*\(\)" "$dir/plugin.sh"; then
    echo credential
  else
    echo -
  fi
}

# Enabled plugins of a group, in name order.
plugins_of() {
  local LC_ALL=C name
  while IFS= read -r name; do
    [[ "$(plugin_group "$(plugin_dir "$name")")" == "$1" ]] && printf '%s\n' "$name"
  done < <(plugins_enabled)
}

# Join names with commas and a final and.
and_words() {
  ((${#} > 1)) || {
    printf '%s' "$1"; return
  }
  local last="${*: -1}" rest="${*:1:$((${#} - 1))}"
  ((${#} > 2)) && rest="${rest// /, }"
  printf '%s and %s' "$rest" "$last"
}

none_on() {
  printf "no %s is on: run 'oshbx plugins enable <%s>'" "${GROUP_NOUN[$1]}" "${GROUP_NOUN[$1]}"
}

# Why NAME can't be the default of GROUP.
not_of_group() {
  local group=$1 name=$2
  local -a on=()
  mapfile -t on < <(plugins_of "$group")
  if ((${#on[@]})); then
    printf "%s is not a %s: the %s on are %s. Run 'oshbx plugins %s default NAME'" \
      "$name" "${GROUP_NOUN[$group]}" "${GROUP_PLURAL[$group]}" "$(and_words "${on[@]}")" "$group"
  else
    printf '%s is not a %s, and %s' "$name" "${GROUP_NOUN[$group]}" "$(none_on "$group")"
  fi
}

# Set KEY=VALUE in config. Writing in place keeps the other lines, a link to it and its mode.
config_set() {
  local file="$OSHBX_CFG/config"
  local -a lines=()
  mkdir -p -- "$OSHBX_CFG"
  [[ ! -f "$file" ]] || mapfile -t lines < <(grep -a -v -E "^$1=" "$file" || true)
  lines+=("$1=$2")
  printf '%s\n' "${lines[@]}" >"$file"
}

plugin_default() {
  local group=$1 name=$2
  plugin_name_ok "$name"
  is_on "$name" || die "${name} is off: run 'oshbx plugins enable ${name}' first"
  [[ "$(plugin_group "$(plugin_dir "$name")")" == "$group" ]] || die "$(not_of_group "$group" "$name")"
  config_set "$group" "$name"
  log "the default ${group} is ${name}"
}

# One line for each plugin. The groups come first.
plugin_list() {
  local only=${1:-} name entry on from group mark
  local -a lines harnesses=() credentials=() others=() of_group=()
  local -A count=()
  printf '%-9s %-4s %-7s %-20s %s\n' GROUP ON DEFAULT NAME FROM
  for group in harness credential; do
    mapfile -t of_group < <(plugins_of "$group")
    count[$group]=${#of_group[@]}
  done
  while IFS= read -r name; do
    entry="$OSHBX_CFG/plugins/$name"
    # A link is the entry, and so is a name that has no bundled directory.
    if [[ -d "$entry" || -L "$entry" || ! -d "$OSHBX_ROOT/plugins/$name" ]]; then from="$entry"; else
      from=bundled
      entry="$OSHBX_ROOT/plugins/$name"
    fi
    group="$(plugin_group "$entry")"
    on=off
    is_on "$name" && on=on
    mark=-
    if [[ "${CFG_DEFAULT[$group]-}" == "$name" ]]; then
      mark="set"
    elif [[ "$on" == on && -z "${CFG_DEFAULT[$group]-}" && "${count[$group]:-0}" == 1 ]]; then
      mark=auto
    fi
    printf -v line '%-9s %-4s %-7s %-20s %s' "$group" "$on" "$mark" "$name" "$from"
    case "$group" in
    harness) harnesses+=("$line") ;;
    credential) credentials+=("$line") ;;
    *) others+=("$line") ;;
    esac
  done < <(
    {
      for entry in "$OSHBX_ROOT/plugins"/* "$OSHBX_CFG/plugins"/*; do
        [[ -d "$entry" || -L "$entry" ]] || continue
        printf '%s\n' "${entry##*/}"
      done
      plugins_enabled
    } | LC_ALL=C sort -u
  )
  for group in harness credential -; do
    [[ -z "$only" || "$only" == "$group" ]] || continue
    lines=()
    case "$group" in
    harness) lines=("${harnesses[@]}") ;;
    credential) lines=("${credentials[@]}") ;;
    *) lines=("${others[@]}") ;;
    esac
    ((${#lines[@]})) || continue
    printf '%s\n' "${lines[@]}"
  done
}

plugin_name_ok() {
  [[ "$1" =~ ^[a-z][a-z0-9-]*$ ]] ||
    die "not a name for a plugin: ${1} (a lowercase letter, then lowercase letters, digits and -)"
}

enable_plugins() {
  local name entry
  local -a names=("${CFG_PLUGINS[@]}") fresh=()
  # Check the names before the line changes.
  for name in "$@"; do
    is_on "$name" && continue
    plugin_name_ok "$name"
    entry="$OSHBX_CFG/plugins/$name"
    [[ ! -e "$entry" && ! -L "$entry" || -d "$entry" ]] ||
      die "plugins/${name} is not a directory: oshbx leaves it (remove it with: rm -- ${entry})"
    [[ -d "$entry" || -d "$OSHBX_ROOT/plugins/$name" ]] ||
      die "no bundled plugin is called ${name} (oshbx plugins lists them)"
    names+=("$name") fresh+=("$name")
  done
  ((${#fresh[@]})) &&
    config_set plugins "$(printf '%s\n' "${names[@]}" | LC_ALL=C sort -u | paste -sd' ' -)"
  for name in "$@"; do
    if is_on "$name"; then log "${name} is on already"; else log "enabled ${name}"; fi
  done
}

disable_plugins() {
  local name entry id
  local -a keep=()
  # Check the names before the line changes.
  for name in "$@"; do plugin_name_ok "$name"; done
  for name in "${CFG_PLUGINS[@]}"; do
    [[ " $* " != *" $name "* ]] && keep+=("$name")
  done
  ((${#keep[@]} == ${#CFG_PLUGINS[@]})) || config_set plugins "${keep[*]}"
  for name in "$@"; do
    if ! is_on "$name"; then
      log "${name} is off already"
      continue
    fi
    log "disabled ${name}"
    entry="$(plugin_dir "$name")"
    if [[ -f "$entry/profile.yaml" ]] && id="$(profile_id "$entry/profile.yaml")" &&
      osx provider get "$id" >/dev/null 2>&1; then
      echo "NOTE: OpenShell still holds provider ${id}: openshell provider delete ${id}"
    fi
  done
}

oshbx_harness() {
  [[ "${OSHBX_PLUGIN_GROUP[$OSHBX_PLUGIN]}" == harness ]] ||
    die "the plugin ${OSHBX_PLUGIN} calls oshbx_harness from a line that doesn't start with it:" \
      "a line of its plugin.sh must start with oshbx_harness"
  ((${#})) || die "oshbx_harness: the command the session of ${OSHBX_PLUGIN} runs is missing"
  [[ -z "${OSHBX_HARNESS_CMD[$OSHBX_PLUGIN]+x}" ]] ||
    die "the harness ${OSHBX_PLUGIN} says twice what its session runs in the sandbox: call oshbx_harness once"
  OSHBX_HARNESS_CMD["$OSHBX_PLUGIN"]="$(join_words "$@")"
}

oshbx_driver() {
  [[ "${OSHBX_PLUGIN_GROUP[$OSHBX_PLUGIN]}" != harness ]] ||
    die "the harness ${OSHBX_PLUGIN} calls oshbx_driver: a harness can't provide a compute driver"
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
# Reject the characters that break mount JSON. The variable keeps the pattern's quotes out of [[ ]].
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
# OSHBX_PERSIST holds directory names only. state.sh saves each one to the machine at a pull.
oshbx_persist() {
  local p
  ((${#} == 1)) || die "usage: oshbx_persist DIR"
  dir_ok "$1" ||
    die "oshbx_persist: not a directory to persist: '${1}' (an absolute path without blanks or quotes)"
  for p in "${OSHBX_PERSIST[@]}"; do
    [[ "$p" != "$1" ]] ||
      die "oshbx_persist: ${1} is persisted already: ${OSHBX_PERSIST_BY[$1]} and ${OSHBX_PLUGIN} both declare it"
  done
  OSHBX_PERSIST+=("$1")
  OSHBX_PERSIST_BY["$1"]=$OSHBX_PLUGIN
}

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
  ((${#})) || set -- "${OSHBX_PLUGINS[@]}"
  for name in "$@"; do
    fn="${name//-/_}_$hook"
    [[ "$(type -t "$fn")" == function ]] || continue
    OSHBX_PLUGIN=$name
    OSHBX_PLUGIN_DIR="${OSHBX_DIR[$name]}"
    "$fn"
  done
}

# Runs in a subshell, where set -e is off. A hook returns its status there instead of calling die.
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
