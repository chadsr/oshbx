# shellcheck shell=bash
# The globals this file fills are read by the other libraries and by the entry point.
# shellcheck disable=SC2004,SC2034,SC2094,SC2153

# Loads every plugin that is on, reading the conf and the drop-ins of each. The checks and the trust
# come next, and the plugin.sh of each last.
load_plugins() {
  local name
  OSHBX_PLUGINS=() OSHBX_NO_HARNESS=() OSHBX_SANDBOX_SH=()
  OSHBX_PLUGIN_GROUP=() OSHBX_DIR=() OSHBX_HARNESS_CMD=() OSHBX_ONCE=() OSHBX_DRIVER_CMD=()
  OSHBX_KEEP=() OSHBX_MOUNT_DECL=() OSHBX_COPY=() OSHBX_CLEAN=() OSHBX_AFTER_PUSH=() OSHBX_CHECK_IMAGE=()
  OSHBX_DIAGNOSE=() OSHBX_INSTRUCT=()
  while IFS= read -r name; do load_plugin "$name"; done < <(plugins_enabled)
  conf_check
  trust_check
  dropin_orphans_warn
  for name in "${OSHBX_PLUGINS[@]}"; do
    [[ -f "${OSHBX_DIR[$name]}/plugin.sh" ]] || continue
    OSHBX_PLUGIN=$name OSHBX_PLUGIN_DIR=${OSHBX_DIR[$name]}
    # Without the directive below, shellcheck cannot know the file and loops on this source.
    # shellcheck source=/dev/null
    source "${OSHBX_DIR[$name]}/plugin.sh"
  done
  bind_driver
}

# Print the names in config, the bundled ones first and those of the configuration folder after, in name order.
# Run it after read_defaults.
plugins_enabled() {
  local LC_ALL=C name
  ((${#CFG_PLUGINS[@]})) || return 0
  for name in "${CFG_PLUGINS[@]}"; do
    [[ -d "$OSHBX_CFG/plugins/$name" ]] && printf '1 %s\n' "$name" || printf '0 %s\n' "$name"
  done | LC_ALL=C sort -u | cut -d' ' -f2-
}

# True when config names the plugin. Run it after read_defaults.
is_on() { [[ "$1" && " ${CFG_PLUGINS[*]} " == *" $1 "* ]]; }

# Print the directory that loads for plugin $1: the user's copy, or else the bundled one.
plugin_dir() {
  local dir="$OSHBX_CFG/plugins/$1"
  [[ -d "$dir" ]] || dir="$OSHBX_ROOT/plugins/$1"
  echo "$dir"
}

plugin_bundled() { [[ "${OSHBX_DIR[$1]}" == "$OSHBX_ROOT/plugins/$1" ]]; }

# True when the directory has one of the six files that make a plugin.
plugin_there() {
  [[ -f "$1/plugin.conf" || -f "$1/plugin.sh" || -f "$1/sandbox.sh" || -d "$1/image" || -f "$1/network.yaml" ||
    -f "$1/profile.yaml" ]]
}

# Load plugin $1 from the configuration folder when it is there, and else the bundled one.
load_plugin() {
  local name=$1
  plugin_prepare "$name"
  plugin_conf "$name"
  [[ -z "$OSHBX_PLUGIN_SANDBOX" ]] || OSHBX_SANDBOX_SH+=("$OSHBX_PLUGIN_SANDBOX")
  # The drop-ins follow the sandbox.sh of the plugin, in name order.
  ((${#OSHBX_PLUGIN_SH[@]})) && OSHBX_SANDBOX_SH+=("${OSHBX_PLUGIN_SH[@]}")
  OSHBX_PLUGINS+=("$name")
  if [[ "${OSHBX_PLUGIN_GROUP[$name]}" != harness ]]; then OSHBX_NO_HARNESS+=("$name"); fi
}

# What loading a plugin and the words of plugins both need before its conf: the checks on the name and the
# directory, then OSHBX_PLUGIN, OSHBX_DIR, OSHBX_PLUGIN_GROUP and OSHBX_PLUGIN_SH, the shell files of the sandbox.
plugin_prepare() {
  local name=$1 dir="$OSHBX_CFG/plugins/$1" sh f out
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
  local group
  group="$(plugin_group "$dir")"
  if [[ "$group" == harness && " $COMMANDS " == *" $name "* ]]; then
    die "the plugin ${name} is named like a command: rename its directory ${dir}" \
      "so that 'oshbx ${name}' stays a command"
  fi
  if [[ "$group" == harness && "$name" == sync ]]; then
    die "no plugin is called sync: rename its directory ${dir}" \
      "(the lock of a session of it would be the lock of every sync)"
  fi
  plugin_there "$dir" ||
    die "the plugin ${name} in ${dir} has none of plugin.conf, plugin.sh, sandbox.sh, image/, network.yaml and" \
      "profile.yaml" "Run 'oshbx plugins disable ${name}'"
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR=$dir
  OSHBX_DIR["$name"]=$dir
  OSHBX_PLUGIN_GROUP["$name"]=$group
  OSHBX_PLUGIN_SH=() OSHBX_PLUGIN_SANDBOX=""
  [[ ! -f "$dir/sandbox.sh" ]] || OSHBX_PLUGIN_SANDBOX="$dir/sandbox.sh"
  plugin_dropins_check "$name"
  while IFS= read -r sh; do
    f="$OSHBX_CFG/plugins/$name.d/$sh"
    if ! out="$(sh -n "$f" 2>&1)"; then
      die "the plugin ${name}: the drop-in ${f} doesn't parse: ${out}" \
        "run 'oshbx plugins disable ${name}' to turn it off"
    fi
    OSHBX_PLUGIN_SH+=("$f")
  done < <(plugin_dropins "$name" sh)
}

# Read the conf of plugin $1 and then its *.conf drop-ins, in name order. Run it after plugin_prepare.
plugin_conf() {
  local name=$1 f
  [[ ! -f "${OSHBX_DIR[$name]}/plugin.conf" ]] || conf_load "${OSHBX_DIR[$name]}/plugin.conf"
  while IFS= read -r f; do conf_load "$OSHBX_CFG/plugins/$name.d/$f" "$f"; done < <(plugin_dropins "$name" conf)
}

# Read with grep, not by sourcing: oshbx lists plugins even when one fails to load.
plugin_group() {
  local dir=$1 name=${1##*/}
  if [[ -f "$dir/plugin.conf" ]] && grep -qE '^[[:space:]]*harness([^[:alnum:]_-]|$)' "$dir/plugin.conf"; then
    echo harness
  elif [[ -f "$dir/plugin.sh" ]] &&
    grep -qE "^[[:space:]]*(function[[:space:]]+)?${name//-/_}_credential[[:space:]]*\(\)" "$dir/plugin.sh"; then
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

# The files of the drop-in directory of plugin $1 with the suffix $2 (conf, sh, yaml), or every drop-in with
# `all`, in name order. A name that starts with . or #, or ends with ~, is nothing.
plugin_dropins() {
  local LC_ALL=C dir="$OSHBX_CFG/plugins/$1.d" f
  [[ -d "$dir" ]] || return 0
  for f in "$dir"/*; do
    [[ -e "$f" || -L "$f" ]] || continue
    printf '%s\n' "${f##*/}"
  done | LC_ALL=C sort | while IFS= read -r f; do
    case "$f" in
    .* | \#* | *~) continue ;;
    esac
    [[ "$2" == all || "$f" == *."$2" ]] && printf '%s\n' "$f"
  done
}

# Stop unless every drop-in of plugin $1 is a regular file named *.conf, *.sh or *.yaml.
plugin_dropins_check() {
  local f p
  local -a drops=()
  mapfile -t drops < <(plugin_dropins "$1" all)
  for f in "${drops[@]}"; do
    p="$OSHBX_CFG/plugins/$1.d/$f"
    [[ -f "$p" && ("$f" == *.conf || "$f" == *.sh || "$f" == *.yaml) ]] ||
      die "the plugin $1: ${p} is no drop-in: a drop-in is a regular file that ends in .conf, .sh or .yaml"
  done
}

# The drop-in directories of the configuration folder whose name is no plugin.
dropin_orphans() {
  local d name
  for d in "$OSHBX_CFG"/plugins/*.d; do
    [[ -d "$d" ]] || continue
    name=${d##*/}
    name=${name%.d}
    [[ -d "$OSHBX_CFG/plugins/$name" ]] && plugin_there "$OSHBX_CFG/plugins/$name" && continue
    [[ -d "$OSHBX_ROOT/plugins/$name" ]] && continue
    printf '%s\n' "${d##*/}"
  done
}

dropin_orphans_warn() {
  local d
  while IFS= read -r d; do
    echo "WARNING: plugins/${d} names no plugin: rename it to <plugin>.d or remove it" >&2
  done < <(dropin_orphans)
}

# Reads the KEY VALUE lines of a conf or of a conf drop-in, never sourcing it. CONF_FILE, CONF_DROPIN and
# CONF_LINE name the line conf_key refuses.
conf_load() {
  local key value
  CONF_FILE=$1 CONF_DROPIN=${2:-}
  while IFS= read -r CONF_LINE || [[ -n "$CONF_LINE" ]]; do
    CONF_LINE="${CONF_LINE#"${CONF_LINE%%[![:space:]]*}"}"
    CONF_LINE="${CONF_LINE%"${CONF_LINE##*[![:space:]]}"}"
    [[ -z "$CONF_LINE" || "$CONF_LINE" == \#* ]] && continue
    key=${CONF_LINE%%[[:space:]]*}
    value=${CONF_LINE#"$key"}
    conf_key "$key" "${value#"${value%%[![:space:]]*}"}"
  done <"$1"
}

conf_refuse() {
  die "the plugin ${OSHBX_PLUGIN}: ${CONF_FILE}: ${CONF_LINE}" "$@" \
    "run 'oshbx plugins disable ${OSHBX_PLUGIN}' to turn it off"
}

# Takes one line of a conf: its key and its value, empty when the key is alone.
conf_key() {
  local key=$1 raw=$2 value fn rest e
  local -a words=()
  if [[ "$key" == network && -n "$CONF_DROPIN" ]]; then
    OSHBX_NETWORK_RESET[$OSHBX_PLUGIN]=x
    return
  fi
  local known=" description harness driver persist cache mount copy clean after_push check_image instruct diagnose "
  case "$known" in
  *" $key "*) ;;
  *) conf_refuse "oshbx doesn't know the key ${key}" ;;
  esac
  if [[ -n "$CONF_DROPIN" && ("$key" == harness || "$key" == driver) ]]; then
    conf_refuse "a ${key} is a plugin of its own: a drop-in never changes what the plugin is"
  fi
  if [[ -z "$raw" ]]; then
    if [[ -n "$CONF_DROPIN" ]]; then
      local resettable=" persist cache mount copy instruct diagnose " runs=" clean after_push check_image "
      case "$resettable" in
      *" $key "*)
        conf_reset "$key"; return
        ;;
      esac
      case "$runs" in
      *" $key "*) conf_refuse "a drop-in can't take away what runs: write the ${key} line to run instead" ;;
      esac
    fi
    conf_refuse "the key ${key} is alone: write its value"
  fi
  if ! conf_expand value "$raw"; then conf_refuse "$CONF_WHY"; fi
  case "$key" in
  description | harness | driver)
    rest="${OSHBX_ONCE[$OSHBX_PLUGIN,$key]-}"
    if [[ -n "$rest" && "${rest%%$'\t'*}" == "$CONF_FILE" ]]; then
      conf_refuse "the key ${key} is there twice:" "${rest#*$'\t'}" "and the line above"
    fi
    OSHBX_ONCE[$OSHBX_PLUGIN,$key]="$CONF_FILE"$'\t'"$CONF_LINE"
    ;;
  esac
  case "$key" in
  description) ;;
  harness) OSHBX_HARNESS_CMD[$OSHBX_PLUGIN]=$value ;;
  driver)
    [[ "$value" =~ ^[a-z][a-z0-9-]*$ ]] ||
      conf_refuse "not a name for a compute driver: '${value}'" \
        "(a lowercase letter, then lowercase letters, digits and -)"
    OSHBX_DRIVER_CMD[$OSHBX_PLUGIN]=$value
    ;;
  persist | cache)
    conf_path "$value" || conf_refuse "$CONF_WHY"
    [[ "$value" == /sandbox/* ]] || conf_refuse "a ${key} line names a directory below /sandbox, never /sandbox itself"
    OSHBX_KEEP+=("$OSHBX_PLUGIN"$'\t'"$key"$'\t'"$value"$'\t'"${CONF_FILE#*"/plugins/"}"$'\t'"$CONF_LINE")
    ;;
  mount)
    read -r -a words <<<"$value"
    [[ ${#words[@]} == 2 || (${#words[@]} == 3 && "${words[2]}" == "ro") ]] ||
      conf_refuse "the form is: mount VOLUME DIR [ro]"
    name_ok "${words[0]}" ||
      conf_refuse "not a name for a volume: '${words[0]}' (a letter or digit, then letters, digits, . _ and -)"
    conf_path "${words[1]}" || conf_refuse "$CONF_WHY"
    OSHBX_MOUNT_DECL+=("$OSHBX_PLUGIN"$'\t'"${words[0]}"$'\t'"${words[1]}"$'\t'"${words[2]:-rw}"$'\t'"$CONF_LINE")
    ;;
  copy)
    read -r -a words <<<"$value"
    ((${#words[@]} >= 2)) || conf_refuse "the form is: copy HOSTDIR SANDBOXDIR [ENTRY...]"
    conf_path "${words[0]}" || conf_refuse "$CONF_WHY"
    conf_copy_src "${words[0]}" || conf_refuse "$CONF_WHY"
    conf_path "${words[1]}" || conf_refuse "$CONF_WHY"
    for e in "${words[@]:2}"; do
      [[ "$e" != */* && "$e" != . && "$e" != .. ]] ||
        conf_refuse "not a name of an entry: '${e}' (a name alone: no slash, . or ..)"
    done
    OSHBX_COPY+=("$OSHBX_PLUGIN"$'\t'"${words[0]}"$'\t'"${words[1]}"$'\t'"${words[*]:2}")
    ;;
  clean | after_push)
    conf_expand _ "$raw" || conf_refuse "$CONF_WHY"
    fn=${raw%% *}
    rest=""
    [[ "$raw" != *" "* ]] || rest=${raw#* }
    [[ "$key" == after_push || -z "$rest" ]] || conf_refuse "the form is: clean FN"
    conf_fn "$fn" || conf_refuse "$CONF_WHY"
    if [[ "$key" == clean ]]; then
      OSHBX_CLEAN+=("$OSHBX_PLUGIN"$'\t'"$fn")
    else OSHBX_AFTER_PUSH+=("$OSHBX_PLUGIN"$'\t'"$fn"$'\t'"$rest"); fi
    ;;
  check_image)
    [[ "$value" != *" "* ]] || conf_refuse "the form is: check_image CMD"
    OSHBX_CHECK_IMAGE+=("$OSHBX_PLUGIN"$'\t'"$value")
    ;;
  instruct)
    [[ "$value" != *"'''"* ]] || conf_refuse "an instruction can't hold three quotes in a row"
    [[ ! "${value//$'\t'/}" =~ [[:cntrl:]] ]] || conf_refuse "an instruction can't hold a control character"
    OSHBX_INSTRUCT+=("$OSHBX_PLUGIN"$'\t'"$value")
    ;;
  diagnose)
    read -r -a words <<<"$value"
    conf_url "${words[0]}" ||
      conf_refuse "not an address oshbx checks: '${words[0]}'" \
        "(http or https at a loopback, private, link-local or unique-local address)"
    rest=${value#*"${words[0]}"}
    OSHBX_DIAGNOSE+=("$OSHBX_PLUGIN"$'\t'"${words[0]}"$'\t'"${rest# }")
    ;;
  esac
}

# Expands STRING into the variable $1: $NAME, ${NAME}, ${NAME:-default} and a ~ at its start.
# A $ in another form makes it return 1.
# Never eval: a quote, a backtick and $( are characters of the value. A $ in another form returns 1 with CONF_WHY.
conf_expand() {
  local __var=$1 __s=$2 __out="" __i=0 __n __c __rest __name __inner __def __depth __j
  CONF_DEPTH=${CONF_DEPTH:-0}
  # shellcheck disable=SC2088  # the patterns compare a literal tilde
  case "$__s" in
  "~" | "~ "* | "~/ "*) __s="$HOME${__s:1}" ;;
  "~/"*) __s="$HOME/${__s:2}" ;;
  esac
  __n=${#__s}
  while ((__i < __n)); do
    __c=${__s:__i:1}
    if [[ "$__c" != '$' ]]; then
      __out+=$__c
      __i=$((__i + 1))
      continue
    fi
    __c=${__s:__i+1:1}
    case "$__c" in
    '$')
      __out+='$'
      __i=$((__i + 2))
      ;;
    '{')
      __rest=${__s:__i+2}
      __depth=1
      for ((__j = 0; __j < ${#__rest}; __j++)); do
        __c=${__rest:__j:1}
        [[ "$__c" != '{' ]] || __depth=$((__depth + 1))
        if [[ "$__c" == '}' ]]; then
          __depth=$((__depth - 1))
          ((__depth)) || break
        fi
      done
      ((__depth == 0)) || {
        CONF_WHY="a \${ without its }"
        return 1
      }
      __inner=${__rest:0:__j}
      __i=$((__i + __j + 3))
      if [[ "$__inner" == *:-* ]]; then
        __name=${__inner%%:-*}
        __def=${__inner#*:-}
        [[ "$__name" =~ ^[a-zA-Z_][a-zA-Z_0-9]*$ ]] || {
          CONF_WHY="can't expand '\${${__inner}}'"
          return 1
        }
        if [[ -n "${!__name-}" ]]; then
          __out+=${!__name}
        else
          # The default is expanded on its own. Its variable is named by depth, as a local one would not return.
          local __t="__expanded_${CONF_DEPTH}"
          CONF_DEPTH=$((CONF_DEPTH + 1))
          conf_expand "$__t" "$__def" || return 1
          __out+="${!__t}"
          CONF_DEPTH=$((CONF_DEPTH - 1))
        fi
      else
        [[ "$__inner" =~ ^[a-zA-Z_][a-zA-Z_0-9]*$ ]] || {
          CONF_WHY="can't expand '\${${__inner}}'"
          return 1
        }
        __out+=${!__inner-}
      fi
      ;;
    [a-zA-Z_]*)
      __rest=${__s:__i+1}
      __name=${__rest%%[^a-zA-Z_0-9]*}
      __out+=${!__name-}
      __i=$((__i + 1 + ${#__name}))
      ;;
    *)
      CONF_WHY="can't expand '\$${__c}': a value may hold \$NAME, \${NAME} or \${NAME:-default},"
      CONF_WHY+=" and \$\$ for a literal \$"
      return 1
      ;;
    esac
  done
  printf -v "$__var" '%s' "$__out"
}

# True when $1 is a path of a conf: absolute, canonical, and free of blanks, of quotes and of control characters.
# CONF_WHY says what fails.
conf_path() {
  local re=$'^/[^[:space:]"[:cntrl:]]+$' seg
  CONF_WHY="a value isn't quoted: '${1}' (write the path as it is, without quotes)"
  [[ "$1" != *\"* && "$1" != *\'* ]] || return 1
  CONF_WHY="not a path oshbx can use: '${1}' (an absolute path without blanks or control characters)"
  [[ "$1" =~ $re && "$1" != */ && "$1" != *//* ]] || return 1
  CONF_WHY="not a canonical path: '${1}' (no . or .. segment)"
  local -a segments=()
  read -r -a segments <<<"${1//\// }"
  for seg in "${segments[@]}"; do
    [[ "$seg" != . && "$seg" != .. ]] || return 1
  done
  CONF_WHY=
  return 0
}

# True when URL is http or https at a literal loopback, private, link-local or unique-local address.
conf_url() {
  local url=$1 host a b
  [[ "$url" =~ ^https?:// ]] || return 1
  host=${url#*://}
  host=${host%%/*}
  host=${host#*@}
  if [[ "$host" == \[* ]]; then
    host=${host#\[}
    host=${host%%\]*}
    host=${host,,}
    [[ "$host" == ::1 || "$host" =~ ^fe[89ab][0-9a-f]: || "$host" =~ ^f[cd][0-9a-f]{2}: ]]
  else
    host=${host%%:*}
    [[ "$host" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    a=$((10#${BASH_REMATCH[1]}))
    b=$((10#${BASH_REMATCH[2]}))
    ((a < 256 && b < 256 && 10#${BASH_REMATCH[3]} < 256 && 10#${BASH_REMATCH[4]} < 256)) || return 1
    [[ "$a" == 127 || "$a" == 10 || ("$a" == 172 && "$b" -ge 16 && "$b" -le 31) ||
      ("$a" == 192 && "$b" == 168) || ("$a" == 169 && "$b" == 254) ]]
  fi
}

# True when oshbx_FN is a function of the sandbox files of the plugin, FN being its name or that and _more.
conf_fn() {
  local fn=${1//-/_} want=${OSHBX_PLUGIN//-/_} f re
  CONF_WHY="not a function of ${OSHBX_PLUGIN}: '${1}'"
  CONF_WHY+=" (write ${OSHBX_PLUGIN//-/_}, or that and _more: oshbx runs oshbx_FN in the sandbox)"
  [[ "$fn" =~ ^[a-zA-Z0-9_-]+$ && ("$fn" == "$want" || "$fn" == "$want"_*) ]] || return 1
  CONF_WHY="the sandbox files of ${OSHBX_PLUGIN} define no function oshbx_${fn}:"
  CONF_WHY+=" define it in its sandbox.sh or in a *.sh drop-in"
  re="^[[:space:]]*(function[[:space:]]+)?oshbx_${fn}[[:space:]]*\(\)"
  for f in "$OSHBX_PLUGIN_SANDBOX" "${OSHBX_PLUGIN_SH[@]}"; do
    [[ -n "$f" ]] || continue
    grep -qE "$re" "$f" && return 0
  done
  return 1
}

# The path $1 with every link of it followed, as far as the path exists.
conf_resolve() {
  local p=$1 rest="" up
  while [[ ! -e "$p" ]]; do
    rest="/${p##*/}$rest"
    p=${p%/*}
    p=${p:-/}
  done
  up="$(cd -P -- "$p" 2>/dev/null && pwd -P)" || up=$p
  [[ "$up" != / ]] || up=""
  echo "${up}${rest}"
}

# True when SRC, the source of a copy line, is below the home directory and isn't one oshbx refuses.
conf_copy_src() {
  local src=$1 real home refused r
  real="$(conf_resolve "$src")"
  home="$(cd -P -- "$HOME" 2>/dev/null && pwd -P)" || home=$HOME
  CONF_WHY="a copy may read a directory below the home directory alone: ${src} resolves to ${real}"
  [[ "$real" == "$home"/* ]] || return 1
  # shellcheck disable=SC2206  # each path is one word
  local -a refused_paths=("$HOME/.ssh" "$HOME/.gnupg" "$HOME/.aws" "$HOME/.password-store" "$OPENSHELL_CFG"
    "$OSHBX_CFG" "$STATE_DIR")
  for refused in "${refused_paths[@]}"; do
    r="$(conf_resolve "$refused")"
    CONF_WHY="a copy may not read ${refused}, nor a directory that contains it: ${src} resolves to ${real}"
    [[ "$real" != "$r" && "$real" != "$r"/* && "$r" != "$real"/* ]] || return 1
  done
  return 0
}

# A key alone in a drop-in: every line of that key read before for the plugin is dropped.
conf_reset() {
  local key=$1 name=$OSHBX_PLUGIN e
  local -a kept=()
  case "$key" in
  persist | cache)
    for e in "${OSHBX_KEEP[@]}"; do
      [[ "${e%%$'\t'*}" == "$name" && "${e#*$'\t'}" == "$key"$'\t'* ]] || kept+=("$e")
    done
    ((${#kept[@]})) && OSHBX_KEEP=("${kept[@]}") || OSHBX_KEEP=()
    ;;
  mount) conf_reset_arr OSHBX_MOUNT_DECL "$name" ;;
  copy) conf_reset_arr OSHBX_COPY "$name" ;;
  instruct) conf_reset_arr OSHBX_INSTRUCT "$name" ;;
  diagnose) conf_reset_arr OSHBX_DIAGNOSE "$name" ;;
  esac
}

conf_reset_arr() {
  local -n arr=$1
  local name=$2 e
  local -a kept=()
  for e in "${arr[@]}"; do
    [[ "${e%%$'\t'*}" == "$name" ]] || kept+=("$e")
  done
  ((${#kept[@]})) && arr=("${kept[@]}") || arr=()
}

# Checks the lines of every plugin against each other, then derives what the core reads from them.
conf_check() {
  local e m name kind dir line vol mode other mname mdir file
  local -a drivers=()
  local -A by=() line_of=()
  OSHBX_PERSIST=() OSHBX_CACHE=() OSHBX_MOUNTS=() OSHBX_DRIVER=""
  OSHBX_PERSIST_BY=() OSHBX_CACHE_BY=() OSHBX_MOUNT_BY=()
  if ((${#OSHBX_DRIVER_CMD[@]})); then
    mapfile -t drivers < <(printf '%s\n' "${!OSHBX_DRIVER_CMD[@]}" | LC_ALL=C sort)
  fi
  if ((${#drivers[@]} > 1)); then
    die "two driver plugins are on: ${drivers[0]} and ${drivers[1]} both hold a driver line" \
      "turn one off: run 'oshbx plugins disable NAME'"
  fi
  if ((${#drivers[@]})); then
    name=${drivers[0]}
    [[ "${OSHBX_PLUGIN_GROUP[$name]}" != harness ]] ||
      die "the harness ${name} holds a driver line: a harness can't provide a compute driver"
    OSHBX_DRIVER=$name
    COMPUTE_DRIVER=${OSHBX_DRIVER_CMD[$name]}
  fi
  for e in "${OSHBX_KEEP[@]}"; do
    name=${e%%$'\t'*}
    e=${e#*$'\t'}
    kind=${e%%$'\t'*}
    e=${e#*$'\t'}
    dir=${e%%$'\t'*}
    line=${e#*$'\t'}
    line="plugins/${line%%$'\t'*}: ${line#*$'\t'}"
    if [[ -n "${by[$dir]-}" ]]; then
      other=${by[$dir]}
      if [[ "$other" == "$name" ]]; then
        die "the plugin ${name} keeps ${dir} as persisted and as cached: ${line_of[$dir]}" "$line" \
          "a directory is one or the other"
      fi
      die "two plugins keep ${dir}: ${other} and ${name}" "${line_of[$dir]}" "$line" \
        "turn one off: run 'oshbx plugins disable NAME'"
    fi
    for other in "${!by[@]}"; do
      if [[ "$dir" == "$other" || "$dir" == "$other"/* || "$other" == "$dir"/* ]]; then
        die "the plugins ${by[$other]} and ${name} keep directories that overlap:" "${line_of[$other]}" "$line" \
          "turn one off: run 'oshbx plugins disable NAME'"
      fi
    done
    for m in "${OSHBX_MOUNT_DECL[@]}"; do
      mname=${m%%$'\t'*}
      m=${m#*$'\t'}
      m=${m#*$'\t'}
      mdir=${m%%$'\t'*}
      if [[ "$dir" == "$mdir" || "$dir" == "$mdir"/* || "$mdir" == "$dir"/* ]]; then
        die "the plugin ${name} keeps a directory that overlaps the mount of ${mname}:" "$line" "${m#*$'\t'}" \
          "turn one off: run 'oshbx plugins disable NAME'"
      fi
    done
    by[$dir]=$name
    line_of[$dir]=$line
    if [[ "$kind" == persist ]]; then
      OSHBX_PERSIST+=("$dir")
      OSHBX_PERSIST_BY[$dir]=$name
    else
      OSHBX_CACHE+=("$dir")
      OSHBX_CACHE_BY[$dir]=$name
    fi
  done
  for e in "${OSHBX_MOUNT_DECL[@]}"; do
    name=${e%%$'\t'*}
    e=${e#*$'\t'}
    vol=${e%%$'\t'*}
    e=${e#*$'\t'}
    dir=${e%%$'\t'*}
    e=${e#*$'\t'}
    mode=${e%%$'\t'*}
    [[ -z "${OSHBX_MOUNT_BY[$dir]-}" ]] ||
      die "two plugins mount a volume at ${dir}: ${OSHBX_MOUNT_BY[$dir]} and ${name}" \
        "turn one off: run 'oshbx plugins disable NAME'"
    OSHBX_MOUNTS+=("$vol $dir $mode")
    OSHBX_MOUNT_BY[$dir]=$name
  done
}

# The conf of plugin NAME at DIR and of its *.conf drop-ins, in the order oshbx reads them.
plugin_confs() {
  local name=$1 f
  [[ ! -f "$2/plugin.conf" ]] || echo "$2/plugin.conf"
  while IFS= read -r f; do echo "$OSHBX_CFG/plugins/$name.d/$f"; done < <(plugin_dropins "$name" conf)
}

# The files of plugin NAME at DIR that oshbx reads, relative to DIR, a drop-in as .d/FILE. Sorted.
plugin_files() {
  local name=$1 dir=$2 f
  for f in plugin.conf plugin.sh sandbox.sh profile.yaml network.yaml; do
    [[ ! -f "$dir/$f" ]] || printf '%s\n' "$f"
  done
  if [[ -d "$dir/image" ]]; then
    while IFS= read -r f; do printf '%s\n' "${f#"$dir"/}"; done < <(find -L "$dir/image" -type f)
  fi
  while IFS= read -r f; do printf '.d/%s\n' "$f"; done < <(plugin_dropins "$name" all)
}

# The wants of plugin NAME at DIR, read with grep and never by sourcing, one to a line.
# Says why on stderr and returns 1 when a conf line is refused.
plugin_wants() {
  local name=$1 dir=$2 f line key value expanded fn
  local -a confs=() shell_files=()
  mapfile -t confs < <(plugin_confs "$name" "$dir")
  value="$(grep -hE '^[[:space:]]*description[[:space:]]+' "${confs[@]}" 2>/dev/null </dev/null | tail -n 1 |
    sed -E 's/^[[:space:]]*description[[:space:]]+//')"
  printf '%s' "$name"
  [[ -z "$value" ]] || printf ': %s' "$value"
  echo
  for f in "${confs[@]}"; do
    [[ -f "$f" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line#"${line%%[![:space:]]*}"}"
      [[ -z "$line" || "$line" == \#* ]] && continue
      key=${line%%[[:space:]]*}
      [[ "$key" != description ]] || continue
      value=${line#"$key"}
      if [[ "$f" == "$dir/plugin.conf" ]]; then printf '%s\n' "$line"; else printf '%s: %s\n' "${f##*/}" "$line"; fi
      if ! conf_expand expanded "${value#"${value%%[![:space:]]*}"}"; then
        echo "the plugin ${name}: ${f}: ${line}" "$CONF_WHY" >&2
        return 1
      fi
      [[ "$expanded" == "${value#"${value%%[![:space:]]*}"}" ]] || printf '  -> %s\n' "$key $expanded"
      [[ "$key" != driver ]] || printf 'host command %s\n' "$expanded"
    done <"$f"
  done
  [[ ! -f "$dir/plugin.sh" ]] || echo "host code"
  shell_files=("$dir/sandbox.sh")
  while IFS= read -r f; do shell_files+=("$OSHBX_CFG/plugins/$name.d/$f"); done < <(plugin_dropins "$name" sh)
  for f in "${shell_files[@]}"; do
    [[ -f "$f" ]] || continue
    sed -nE 's/^[[:space:]]*(function[[:space:]]+)?(oshbx_[a-zA-Z0-9_]+)[[:space:]]*\(\).*/\2/p' "$f" |
      while IFS= read -r fn; do
        if [[ "$f" == "$dir/sandbox.sh" ]]; then echo "sandbox $fn"; else echo "${f##*/}: sandbox $fn"; fi
      done
  done
  if [[ -d "$dir/image" ]]; then
    while IFS= read -r f; do printf 'layer %s\n' "${f#"$dir"/}"; done < <(find -L "$dir/image" -type f | LC_ALL=C sort)
  fi
  [[ ! -f "$dir/network.yaml" ]] || echo "network rules of $dir/network.yaml"
  while IFS= read -r f; do echo "network rules of $OSHBX_CFG/plugins/$name.d/$f"; done < <(plugin_dropins "$name" yaml)
  if [[ -f "$dir/profile.yaml" ]]; then
    echo "profile $(awk '/^id:/{print $2; exit}' "$dir/profile.yaml")"
    grep -qE '^[[:space:]]*allow_all_known_mcp_methods:[[:space:]]*true' "$dir/profile.yaml" && echo "mcp: every tool"
  fi
  return 0
}

# The files of a copy, in the configuration folder, of bundled plugin $1 that differ from the bundled ones.
copy_diff() {
  local name=$1
  local a="$OSHBX_ROOT/plugins/$name/" b="$OSHBX_CFG/plugins/$name/"
  diff -rq "$a" "$b" | awk -v a="$a" -v b="$b" '
    $1 == "Files" { print substr($4, length(b) + 1) }
    $1 == "Only" { sub(/:$/, "", $3); if (index($3, a) == 1) print substr($3, length(a) + 1) "/" $4;
      else if (index($3, b) == 1) print substr($3, length(b) + 1) "/" $4 }' || true
}

# One sha256sum line per file oshbx reads of plugin $1 of the configuration folder.
trust_hashes() {
  local name=$1 f out
  local -a files=() args=()
  mapfile -t files < <(plugin_files "$name" "$OSHBX_CFG/plugins/$name" | LC_ALL=C sort)
  for f in "${files[@]}"; do
    if [[ "$f" == .d/* ]]; then args+=("$name.d/${f#.d/}"); else args+=("$name/$f"); fi
  done
  ((${#args[@]})) || return 0
  # A file oshbx can't read gets a line of its own. The record is then the same as long as the file can't
  # be read.
  if ! out="$(cd -- "$OSHBX_CFG/plugins" && sha256sum "${args[@]}" 2>/dev/null)"; then
    out=""
    for f in "${args[@]}"; do
      out+="$(cd -- "$OSHBX_CFG/plugins" && sha256sum "$f" 2>/dev/null || printf 'unreadable  %s\n' "$f")"$'\n'
    done
  fi
  sed -E "s#  ${name}\.d/#  .d/#; s#  ${name}/#  #" <<<"$out"
}

# The part of the record of plugin $1 after the separator: its hashes. WANT selects the wants before it instead.
trust_record_part() {
  local rec="$STATE_DIR/trust/$1"
  if [[ "${2:-}" == wants ]]; then awk '/^--$/{f = 1; next} !f' "$rec"; else awk 'f; /^--$/{f = 1}' "$rec"; fi
}

# Writes the record of plugin $1 of the configuration folder. The wants shown come first, and the hash of
# each file follows a separator line.
# Returns 1, saying why on stderr, when it can't.
trust_record() {
  local name=$1 rec="$STATE_DIR/trust/$1" err
  err="$({
    mkdir -p -- "$STATE_DIR/trust" &&
      {
        plugin_wants "$name" "$OSHBX_CFG/plugins/$name"
        echo --
        trust_hashes "$name"
      } >"$rec.tmp" &&
      mv -f -- "$rec.tmp" "$rec"
  } 2>&1)" || {
    echo "cannot record the trust of ${name}: ${err:-the state folder cannot be written}" >&2
    return 1
  }
}

trust_forget() { rm -f -- "$STATE_DIR/trust/$1"; }

# Prints untrusted, changed or trusted for plugin $1 of the configuration folder.
trust_state() {
  local rec="$STATE_DIR/trust/$1"
  [[ -f "$rec" ]] || {
    echo untrusted
    return
  }
  if [[ "$(trust_record_part "$1")" == "$(trust_hashes "$1")" ]]; then echo trusted; else echo changed; fi
}

# The want lines added (+) and removed (-) since the record of plugin $1, and the files that differ.
trust_diff() {
  diff -u <(trust_record_part "$1" wants) <(plugin_wants "$1" "$OSHBX_CFG/plugins/$1") | tail -n +3 |
    sed -n -e 's/^+/+ /p' -e 's/^-/- /p' || true
  diff -u <(trust_record_part "$1") <(trust_hashes "$1") | tail -n +3 | awk '
    /^-/ { old[$2] = 1 }
    /^\+/ { new[$2] = 1 }
    END {
      for (f in new) print (f in old ? "changed: " : "added: ") f
      for (f in old) if (!(f in new)) print "missing: " f
    }' || true
}

# Stops when a plugin of the configuration folder that is on has no record or another hash than its record.
trust_check() {
  local name state
  local -a bad=() changed=() sorted=() msg=()
  for name in "${OSHBX_PLUGINS[@]}"; do
    plugin_bundled "$name" && continue
    state="$(trust_state "$name")"
    [[ "$state" == trusted ]] || bad+=("$name")
    [[ "$state" != changed ]] || changed+=("$name")
  done
  ((${#bad[@]})) || return 0
  mapfile -t sorted < <(printf '%s\n' "${bad[@]}" | LC_ALL=C sort)
  if ((${#sorted[@]} == 1)) && ((${#changed[@]} == 0)); then
    msg=("the plugin ${sorted[0]} is on and was never trusted: run 'oshbx plugins enable ${sorted[0]}'")
  elif ((${#sorted[@]} == 1)); then
    msg=("the plugin ${sorted[0]} changed since it was trusted: run 'oshbx plugins enable ${sorted[0]}'")
  else
    msg=("the plugins $(and_words "${sorted[@]}") are on and not trusted as they are:"
      "run 'oshbx plugins enable ${sorted[*]}'")
  fi
  for name in "${changed[@]}"; do msg+=($'\n  '"${name}:"$'\n'"$(trust_diff "$name" | sed 's/^/    /')"); done
  ((${#changed[@]} == 0)) || msg+=($'\n'"to turn one off instead: run 'oshbx plugins disable NAME'")
  die "${msg[*]}"
}

# The overview, one line for each plugin, those on first. In each half come the plugins that start
# sessions, then the credential plugins and the rest.
plugin_list() {
  local only=${1:-} name path from group label on mark rank on_rank def_rank tier trust c line key
  local -a of_group=() keys=() drops=() left=() row=() sorted=() widths=(0 0 0 0 0 0 0)
  local -a table=("GROUP"$'\t'"ON"$'\t'"DEFAULT"$'\t'"NAME"$'\t'"FROM"$'\t'"TIER"$'\t'"TRUST")
  local -A count=() seen=()
  for group in harness credential; do
    mapfile -t of_group < <(plugins_of "$group")
    count[$group]=${#of_group[@]}
  done
  for path in "$OSHBX_ROOT/plugins"/* "$OSHBX_CFG/plugins"/* "${CFG_PLUGINS[@]}"; do
    name=${path##*/}
    [[ -e "$path" || "$name" != *'*'* ]] || continue
    [[ -z "${seen[$name]-}" ]] || continue
    seen[$name]=1
    [[ "$name" != *.d ]] || continue
    from="$OSHBX_CFG/plugins/$name"
    if [[ -d "$from" ]]; then
      plugin_there "$from" || continue
      path=$from
    elif [[ -L "$from" ]]; then
      path=$from
    elif [[ -d "$OSHBX_ROOT/plugins/$name" ]]; then
      path="$OSHBX_ROOT/plugins/$name"
      from=bundled
    elif [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]]; then
      path=$from
    else
      left+=("$name")
      continue
    fi
    group="$(plugin_group "$path")"
    on=off on_rank=1
    if is_on "$name"; then on=on on_rank=0; fi
    mark=- def_rank=1
    if [[ "${CFG_DEFAULT[$group]-}" == "$name" ]]; then
      mark=set def_rank=0
    elif [[ "$on" == on && -z "${CFG_DEFAULT[$group]-}" && "${count[$group]:-0}" == 1 ]]; then
      mark=auto
    fi
    label=$group
    case "$group" in
    harness) rank=0 ;;
    credential) rank=1 ;;
    *) rank=2 label=plugin ;;
    esac
    mapfile -t drops < <(plugin_dropins "$name" all)
    ((${#drops[@]})) && from+=" + ${#drops[@]} drop-ins"
    tier=data
    [[ ! -f "$path/plugin.sh" ]] || tier=code
    trust=-
    if [[ "$on" == on ]]; then
      if [[ "$path" == "$OSHBX_ROOT/plugins/$name" ]]; then trust=trusted; else trust="$(trust_state "$name")"; fi
    fi
    key="${on_rank}${rank}${def_rank}${name}"
    keys+=("$key"$'\t'"$label"$'\t'"$on"$'\t'"$mark"$'\t'"$name"$'\t'"$from"$'\t'"$tier"$'\t'"$trust")
  done
  ((${#keys[@]})) && mapfile -t sorted < <(printf '%s\n' "${keys[@]}" | LC_ALL=C sort | cut -f2-)
  table+=("${sorted[@]}")
  for line in "${table[@]}"; do
    IFS=$'\t' read -r -a row <<<"$line"
    for c in 0 1 2 3 4 5 6; do
      ((${#row[c]} > widths[c])) && widths[c]=${#row[c]}
    done
  done
  for line in "${table[@]}"; do
    IFS=$'\t' read -r -a row <<<"$line"
    [[ "$line" == "${table[0]}" || -z "$only" || "${row[0]}" == "$only" ]] || continue
    printf '%-*s %-*s %-*s %-*s %-*s %-*s %s\n' "${widths[0]}" "${row[0]}" "${widths[1]}" "${row[1]}" \
      "${widths[2]}" "${row[2]}" "${widths[3]}" "${row[3]}" "${widths[4]}" "${row[4]}" "${widths[5]}" "${row[5]}" \
      "${row[6]}"
  done
  ((${#left[@]})) && printf 'left out of plugins=, as it is no name: %s\n' "${left[*]}"
  while IFS= read -r name; do
    echo "plugins/${name} names no plugin: rename it to <plugin>.d or remove it"
  done < <(dropin_orphans)
}

# Set KEY=VALUE in config, in place of its line and with the comment at its end kept. A second KEY= line goes.
# Writing in place keeps the other lines, a link to it and its mode.
config_set() {
  local file="$OSHBX_CFG/config" key=$1 value=$2 line comment written=0
  local -a lines=()
  mkdir -p -- "$OSHBX_CFG"
  if [[ ! -f "$file" ]]; then
    printf '%s=%s\n' "$key" "$value" >"$file"
    return
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "$key="* ]]; then
      ((written)) && continue
      written=1
      comment=""
      [[ "$line" =~ ^[^#]*([[:space:]]+#.*)$ ]] && comment="${BASH_REMATCH[1]}"
      line="${key}=${value}${comment}"
    fi
    lines+=("$line")
  done <"$file"
  ((written)) || lines+=("$key=$value")
  printf '%s\n' "${lines[@]}" >"$file"
}

# Stops when a plugin that is on has a driver line and plugin $1 has one too.
driver_conflict() {
  local name=$1 other conf
  for other in "${CFG_PLUGINS[@]}"; do
    [[ "$other" != "$name" ]] || continue
    conf="$(plugin_dir "$other")/plugin.conf"
    if [[ -f "$conf" ]] && grep -qE '^[[:space:]]*driver[[:space:]]' "$conf"; then
      die "two driver plugins: ${other} is on and ${name} holds a driver line too:" \
        "run 'oshbx plugins disable ${other}' first"
    fi
  done
}

# Turn on each plugin named: a bundled one at once, one of the configuration folder once the user agrees.
enable_plugins() {
  local name dir answer yes=${PLUGINS_YES:-0} new_driver=""
  local -a already=() plain=() ask=() agreed=() refused=() names=("${CFG_PLUGINS[@]}") left=() valid=()
  # Every refusal comes before any question.
  for name in "$@"; do
    plugin_name_ok "$name"
    local reserved=" enable disable wants harness credential default "
    case "$reserved" in
    *" $name "*)
      die "a plugin can't be named like a word of oshbx plugins: ${name}" \
        "(enable, disable, wants, harness, credential and default are its words)"
      ;;
    esac
    dir="$OSHBX_CFG/plugins/$name"
    [[ ! -e "$dir" && ! -L "$dir" || -d "$dir" ]] ||
      die "plugins/${name} is not a directory: oshbx leaves it (remove it with: rm -- ${dir})"
    if [[ -d "$dir" ]]; then
      plugin_there "$dir" ||
        die "plugins/${name} holds none of plugin.conf, plugin.sh, sandbox.sh, image/, network.yaml and profile.yaml:" \
          "a plugin needs one of them"
    elif [[ ! -d "$OSHBX_ROOT/plugins/$name" ]]; then
      die "no bundled plugin is called ${name} (oshbx plugins lists them)"
    fi
  done
  config_check
  # The conf of every name is read, bundled or not: a driver line of a bundled one counts too.
  for name in "$@"; do
    plugin_prepare "$name"
    plugin_conf "$name"
    if [[ -n "${OSHBX_DRIVER_CMD[$name]-}" ]]; then
      [[ -z "$new_driver" ]] ||
        die "two driver plugins: ${new_driver} and ${name} both hold a driver line: turn one on alone"
      driver_conflict "$name"
      new_driver=$name
    fi
    if [[ ! -d "$OSHBX_CFG/plugins/$name" ]]; then
      if is_on "$name"; then already+=("$name"); else plain+=("$name"); fi
    elif is_on "$name" && [[ "$(trust_state "$name")" == trusted ]]; then already+=("$name"); else ask+=("$name"); fi
  done
  for name in "${ask[@]}"; do
    answer=yes
    if ((yes == 0)); then
      echo "the plugin ${name} asks for:"
      if is_on "$name" && [[ "$(trust_state "$name")" == changed ]]; then
        echo "it changed since it was trusted:"
        trust_diff "$name"
      else
        plugin_wants "$name" "$OSHBX_CFG/plugins/$name" || die "the plugin ${name}: a conf line is refused"
        [[ ! -d "$OSHBX_ROOT/plugins/$name" ]] ||
          echo "replaces the bundled ${name}; files that differ: $(copy_diff "$name" | paste -sd' ' -)"
      fi
      printf 'Turn %s on? [y/N] ' "$name"
      answer=""
      IFS= read -r answer || echo "no answer: run 'oshbx plugins enable --yes ${name}'"
    fi
    case "$answer" in
    y | yes) agreed+=("$name") ;;
    *) refused+=("$name") ;;
    esac
  done
  # The record is written before config. A state folder that can't be written stops the command here,
  # before config changes.
  for name in "${agreed[@]}"; do trust_record "$name" || exit 1; done
  if ((${#plain[@]} || ${#agreed[@]})); then
    for name in "${names[@]}"; do
      if [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]]; then valid+=("$name"); else left+=("$name"); fi
    done
    config_set plugins "$(printf '%s\n' "${valid[@]}" "${plain[@]}" "${agreed[@]}" | LC_ALL=C sort -u | paste -sd' ' -)"
    ((${#left[@]})) && log "left out of plugins=, as it is no name: ${left[*]}"
  fi
  for name in "${plain[@]}" "${agreed[@]}"; do log "enabled ${name}"; done
  for name in "${already[@]}"; do log "${name} is on already"; done
  for name in "${refused[@]}"; do
    if is_on "$name"; then
      echo "${name} stays on as it was, and the next command stops on it: run 'oshbx plugins disable ${name}'"
    else
      echo "${name} stays off"
    fi
  done
  ((${#refused[@]} == 0)) || exit 1
}

# Removes from OpenShell the provider the profile brought, then the profile, where the setup imported it.
# Warns with the command to run by hand.
provider_remove() {
  local name=$1 file=$2 id held=0 warn=""
  id="$(profile_id "$file")"
  if osx provider get "$id" >/dev/null 2>&1; then
    if osx provider delete "$id" >/dev/null 2>&1; then
      log "removed the provider ${id} and the credential it held, which isn't printed"
    else
      held=1
      warn="openshell provider delete ${id} openshell profile delete ${id} --global"
    fi
  fi
  if [[ "$held" == 0 ]] && osx profile describe "$id" --global >/dev/null 2>&1; then
    if osx profile delete "$id" --global >/dev/null 2>&1; then
      log "removed the profile ${id}"
    else warn="openshell profile delete ${id} --global"; fi
  fi
  [[ -z "$warn" ]] || echo "WARNING: OpenShell still holds what the plugin ${name} set up, run by hand: ${warn}"
}

# Turns off each plugin named: out of config and its record removed, and OpenShell forgets its provider
# and its profile.
disable_plugins() {
  local name entry group
  local -a keep=() left=() confs=()
  for name in "$@"; do plugin_name_ok "$name"; done
  config_check
  for name in "${CFG_PLUGINS[@]}"; do
    [[ " $* " != *" $name "* ]] || continue
    if [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]]; then keep+=("$name"); else left+=("$name"); fi
  done
  if ((${#keep[@]} != ${#CFG_PLUGINS[@]})); then
    config_set plugins "$(printf '%s\n' "${keep[@]}" | LC_ALL=C sort -u | paste -sd' ' -)"
    ((${#left[@]})) && log "left out of plugins=, as it is no name: ${left[*]}"
  fi
  for name in "$@"; do
    if is_on "$name"; then log "disabled ${name}"; else log "${name} is off already"; fi
    trust_forget "$name"
    for group in harness credential; do
      [[ "${CFG_DEFAULT[$group]-}" != "$name" ]] || config_set "$group" ""
    done
    entry="$(plugin_dir "$name")"
    [[ ! -f "$entry/profile.yaml" ]] || provider_remove "$name" "$entry/profile.yaml"
    mapfile -t confs < <(plugin_confs "$name" "$entry")
    if ((${#confs[@]})) && grep -qE '^[[:space:]]*(persist|cache)[[:space:]]' "${confs[@]}"; then
      echo "what oshbx saved for ${name} stays and comes back when ${name} is turned on again"
    fi
    if [[ -s "$STATE_DIR/profiles.sha256" ]] && grep -qF "  $entry/" "$STATE_DIR/profiles.sha256"; then
      grep -v -F "  $entry/" "$STATE_DIR/profiles.sha256" >"$STATE_DIR/profiles.sha256.tmp" || true
      mv -f -- "$STATE_DIR/profiles.sha256.tmp" "$STATE_DIR/profiles.sha256"
    fi
  done
}

plugin_name_ok() {
  [[ "$1" =~ ^[a-z][a-z0-9-]*$ ]] ||
    die "not a name for a plugin: ${1} (a lowercase letter, then lowercase letters, digits and -)"
}

plugin_default() {
  local group=$1 name=$2
  plugin_name_ok "$name"
  config_check
  [[ "$(plugin_group "$(plugin_dir "$name")")" == "$group" ]] || die "$(not_of_group "$group" "$name")"
  is_on "$name" || die "${name} is off: run 'oshbx plugins enable ${name}' first"
  config_set "$group" "$name"
  log "the default ${group} is ${name}"
}

# Print the wants of each plugin named, on or off, bundled or not, asking nothing.
plugins_wants() {
  local name dir rc=0
  for name in "$@"; do
    dir="$OSHBX_CFG/plugins/$name"
    [[ -d "$dir" ]] || dir="$OSHBX_ROOT/plugins/$name"
    if [[ ! "$name" =~ ^[a-z][a-z0-9-]*$ ]] || [[ ! -d "$dir" ]] || ! plugin_there "$dir"; then
      echo "oshbx: no plugin is called ${name} (oshbx plugins lists them)" >&2
      rc=1
      continue
    fi
    if [[ "$dir" == "$OSHBX_CFG/plugins/$name" ]]; then
      plugin_prepare "$name"
      plugin_conf "$name"
    fi
    plugin_wants "$name" "$dir" || rc=1
    [[ "$dir" != "$OSHBX_CFG/plugins/$name" || ! -d "$OSHBX_ROOT/plugins/$name" ]] ||
      echo "replaces the bundled ${name}; files that differ: $(copy_diff "$name" | paste -sd' ' -)"
  done
  return "$rc"
}

# The file a bundled plugin that starts sessions reads on the host, for instruct lines that no layer writes.
harness_host_file() {
  case "$1" in
  opencode) echo "${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md" ;;
  claude) echo "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md" ;;
  codex) echo "${CODEX_HOME:-$HOME/.codex}/AGENTS.md" ;;
  *) echo "the instructions file of ${1}" ;;
  esac
}

# Join names with commas and a final and.
and_words() {
  ((${#} > 1)) || {
    printf '%s' "$1"
    return
  }
  local last="${*: -1}" rest="${*:1:$((${#} - 1))}"
  ((${#} > 2)) && rest="${rest// /, }"
  printf '%s and %s' "$rest" "$last"
}

# A driver plugin to turn on: docker when it's off, else podman.
driver_hint() {
  if is_on docker; then echo podman; else echo docker; fi
}

none_on() {
  local -a off=()
  mapfile -t off < <(off_of_group "$1")
  ((${#off[@]})) || {
    printf "no %s is on" "${GROUP_NOUN[$1]}"
    return
  }
  printf "no %s is on: run 'oshbx plugins enable %s'" "${GROUP_NOUN[$1]}" "${off[0]}"
  ((${#off[@]} == 1)) || printf " (the %s there are: %s)" "${GROUP_PLURAL[$1]}" "$(and_words "${off[@]}")"
}

# The plugins of group $1 that are off, bundled or of the configuration folder, in name order.
off_of_group() {
  local LC_ALL=C d
  for d in "$OSHBX_ROOT/plugins"/* "$OSHBX_CFG/plugins"/*; do
    [[ -d "$d" && "$(plugin_group "$d")" == "$1" ]] || continue
    is_on "${d##*/}" || printf '%s\n' "${d##*/}"
  done | LC_ALL=C sort -u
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

bind_driver() {
  local hook
  [[ -n "$OSHBX_DRIVER" ]] || return 0
  for hook in "${COMPUTE_DRIVER_HOOKS[@]}"; do
    [[ "$(type -t "${OSHBX_DRIVER//-/_}_driver_$hook")" != function ]] || continue
    eval "${OSHBX_DRIVER//-/_}_driver_$hook() { compute_driver_$hook \"\$@\"; }"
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

# Runs hook $2 of plugin $1 when the plugin defines it. Call sites must not run inside if/|| so a failing hook
# aborts under set -e, as inline code would. The ERR trap of oshbx then prints the plugin and the hook.
run_hook_one() {
  local name=$1 hook=$2
  shift 2
  [[ "$(type -t "${name//-/_}_$hook")" == function ]] || return 0
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR=${OSHBX_DIR[$name]}
  # OSHBX_HOOK is read by the ERR trap of the entry point.
  # shellcheck disable=SC2034
  OSHBX_HOOK="$name $hook"
  "${name//-/_}_$hook" "$@"
  OSHBX_HOOK=""
}

run_hook() {
  local hook=$1 name
  if ((${#} == 1)); then set -- "${OSHBX_PLUGINS[@]}"; else shift; fi
  for name in "$@"; do run_hook_one "$name" "$hook"; done
}

# Runs, plugin by plugin in load order, hook $1 of each plugin and then the lines of each KEY:RUNNER pair
# that follows, a pair for a key of its conf. Its hook runs first, then its lines in the order of the pairs.
plugin_phase() {
  local hook=$1 name spec
  shift
  for name in "${OSHBX_PLUGINS[@]}"; do
    [[ "$hook" == - ]] || run_hook_one "$name" "$hook"
    for spec in "$@"; do plugin_lines "$name" "${spec%%:*}" "${spec#*:}"; done
  done
}

# Runs each line of key $2 of the conf of plugin $1 through the function $3.
plugin_lines() {
  local -n conf_lines=$2
  local e
  for e in "${conf_lines[@]}"; do
    [[ "${e%%$'\t'*}" == "$1" ]] || continue
    OSHBX_PLUGIN=$1
    OSHBX_PLUGIN_DIR=${OSHBX_DIR[$1]}
    "$3" "${e#*$'\t'}"
  done
}

# Runs in a subshell, where set -e is off. A hook returns its status there instead of calling die.
capture_hook() (
  local name=$1
  OSHBX_PLUGIN=$name
  OSHBX_PLUGIN_DIR=${OSHBX_DIR[$name]}
  "${name//-/_}_$2" "${@:3}"
)

join_words() {
  local IFS=$'\n'
  printf '%s' "$*"
}
