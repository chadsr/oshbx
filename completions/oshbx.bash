# shellcheck shell=bash

# The configuration folder of oshbx, and the directory of the entry point, which holds the bundled plugins.
# Both are read at each completion, so that a plugin turned on later is offered.
_oshbx_places() {
  _OSHBX_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/oshbx"
  _OSHBX_ROOT="$(dirname "$(readlink -f "$(command -v oshbx)" 2>/dev/null)")"
}

# Print the directory that oshbx loads for plugin $1: the copy in the configuration folder, or the bundled one.
_oshbx_plugin_dir() {
  local d="$_OSHBX_CFG/plugins/$1"
  [[ -d "$d" ]] || d="$_OSHBX_ROOT/plugins/$1"
  printf '%s\n' "$d"
}

# Print each plugin, bundled or in the configuration folder, one name per line, in name order.
_oshbx_plugins() {
  local d
  for d in "$_OSHBX_CFG/plugins"/* "$_OSHBX_ROOT/plugins"/*; do
    [[ -d "$d" && "${d##*/}" =~ ^[a-z][a-z0-9-]*$ ]] || continue
    printf '%s\n' "${d##*/}"
  done | LC_ALL=C sort -u
}

# Print the plugins that are on, one name per line, as the plugins= line of config names them.
_oshbx_on() {
  sed -n 's/^plugins=//p' "$_OSHBX_CFG/config" 2>/dev/null | sed -E 's/[[:space:]]+(#.*)?$//' |
    tr -s '[:space:]' '\n' | grep -E '^[a-z][a-z0-9-]*$' || true
}

# Print the plugins that are on in the group $1, one name per line.
_oshbx_on_in_group() {
  local name
  while IFS= read -r name; do _oshbx_is_on "$name" && printf '%s\n' "$name"; done < <(_oshbx_group "$1")
  return 0
}

# True when plugin $1 is on.
_oshbx_is_on() {
  local name
  while IFS= read -r name; do [[ "$name" != "$1" ]] || return 0; done < <(_oshbx_on)
  return 1
}

# Print the plugins of group $1, read with grep alone. A plugin that starts sessions says so in its plugin.conf,
# and a credential plugin defines a hook with its name in its plugin.sh.
_oshbx_group() {
  local name d
  while IFS= read -r name; do
    d="$(_oshbx_plugin_dir "$name")"
    if [[ "$1" == harness ]]; then
      if [[ -f "$d/plugin.conf" ]] && grep -qE '^[[:space:]]*harness([^[:alnum:]_-]|$)' "$d/plugin.conf"; then
        printf '%s\n' "$name"
      fi
    elif [[ -f "$d/plugin.sh" ]] &&
      grep -qE "^[[:space:]]*(function[[:space:]]+)?${name//-/_}_credential[[:space:]]*\(\)" "$d/plugin.sh"; then
      printf '%s\n' "$name"
    fi
  done < <(_oshbx_plugins)
  return 0
}

_oshbx_is_harness() {
  local w
  while IFS= read -r w; do [[ "$w" != "$1" ]] || return 0; done < <(_oshbx_on_in_group harness)
  return 1
}

# Print the names to offer after plugins $1 (enable, disable or wants), minus those typed in ${@:2}.
# enable takes the plugins that are off, disable those that are on, wants every plugin.
_oshbx_plugins_after() {
  local name typed=" ${*:2} "
  while IFS= read -r name; do
    [[ "$typed" != *" $name "* ]] || continue
    case "$1" in
    enable) _oshbx_is_on "$name" && continue ;;
    disable) _oshbx_is_on "$name" || continue ;;
    esac
    printf '%s\n' "$name"
  done < <(_oshbx_plugins)
  return 0
}

_oshbx_dirs() {
  local p="${1/#\~/"$HOME"}" e
  while IFS= read -r e; do
    [[ "${p##*/}" == .* || "${e##*/}" != .* ]] || continue # hidden unless asked for
    [[ "$1" != \~* ]] || e="${e/#"$HOME"/\~}"
    COMPREPLY+=("$e")
  done < <(compgen -d -- "$p")
}

_oshbx() {
  local cur="${COMP_WORDS[COMP_CWORD]}" first sub w i name
  local cmds="push pull stop rebuild discard prune setup ls halt diagnose help completion plugins"
  local -a words=() before=()
  COMPREPLY=()
  compopt -o filenames
  _oshbx_places
  # The value of the `with` flag or of -w is a path, which the shell completes.
  case "${COMP_WORDS[COMP_CWORD - 1]:-}" in --with | -w)
    compopt -o default; return
    ;;
  esac
  # The words before the current one, without the `with` flag or -w and the PATH after each.
  for ((i = 1; i < COMP_CWORD; i++)); do
    case "${before[-1]:-}" in
    --with | -w) unset 'before[-1]' ;;
    *) before+=("${COMP_WORDS[i]}") ;;
    esac
  done
  first="${before[0]:-}"
  sub="${before[1]:-}"
  if ((COMP_CWORD == 1)); then
    read -r -a words <<<"$cmds -v --version --with -w"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_on_in_group harness)
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 0)); then
    # After the pairs, a session starts with another pair or a plugin that runs an agent.
    read -r -a words <<<"--with -w"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_on_in_group harness)
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 1)); then
    case "$first" in
    pull)
      words=(--force)
      _oshbx_dirs "$cur"
      ;;
    prune) words=(--state) ;;
    completion) words=(bash zsh fish) ;;
    push)
      words=(--with -w)
      _oshbx_dirs "$cur"
      ;;
    stop | rebuild) _oshbx_dirs "$cur" ;;
    discard)
      words=(--state)
      _oshbx_dirs "$cur"
      ;;
    setup | ls | halt | diagnose | help) ;;
    plugins) words=(enable disable wants harness credential) ;;
    *) _oshbx_is_harness "$first" && _oshbx_dirs "$cur" ;;
    esac
  elif ((${#before[@]} == 2)); then
    case "$first $sub" in
    "pull --force" | "discard --state") _oshbx_dirs "$cur" ;;
    "plugins harness" | "plugins credential") words=(default) ;;
    "plugins enable")
      # The yes flag goes before the names, and only at the first place.
      words=(--yes)
      while IFS= read -r name; do words+=("$name"); done < <(_oshbx_plugins_after enable)
      ;;
    "plugins disable" | "plugins wants")
      while IFS= read -r name; do words+=("$name"); done < <(_oshbx_plugins_after "$sub")
      ;;
    esac
  elif [[ "$first" == plugins ]]; then
    case "$sub" in
    # After a name, offer the plugins that aren't typed yet. The yes flag, typed first, doesn't count as a name.
    enable | disable | wants)
      local -a typed=()
      for name in "${before[@]:2}"; do
        [[ "$name" != --yes ]] || continue
        typed+=("$name")
      done
      while IFS= read -r name; do words+=("$name"); done < <(_oshbx_plugins_after "$sub" "${typed[@]}")
      ;;
    harness | credential)
      [[ "${before[2]:-}" == default && ${#before[@]} == 3 ]] &&
        while IFS= read -r name; do words+=("$name"); done < <(_oshbx_group "$sub")
      ;;
    esac
  fi
  for w in "${words[@]}"; do [[ "$w" == "$cur"* ]] && COMPREPLY+=("$w"); done
}

complete -F _oshbx oshbx
