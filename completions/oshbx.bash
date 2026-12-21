# shellcheck shell=bash

# Print the plugins on that belong to the group $1. oshbx reads plugin.sh at each completion.
_oshbx_group() {
  local d name root
  root="$(dirname "$(readlink -f "$(command -v oshbx)" 2>/dev/null)")"
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    d="${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/plugins/$name"
    [[ -d "$d" ]] || d="$root/plugins/$name"
    [[ -f "$d/plugin.sh" ]] || continue
    if [[ "$1" == harness ]]; then
      grep -qE '^[[:space:]]*oshbx_harness([^[:alnum:]_]|$)' "$d/plugin.sh" && printf '%s\n' "$name"
    else
      grep -qE "^[[:space:]]*${name//-/_}_credential[[:space:]]*\(\)" "$d/plugin.sh" && printf '%s\n' "$name"
    fi
  done < <(sed -n 's/^plugins=//p' "${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/config" 2>/dev/null |
    sed -E 's/[[:space:]]+(#.*)?$//' | tr -s '[:space:]' '\n')
}

_oshbx_is_harness() {
  local w
  while IFS= read -r w; do [[ "$w" != "$1" ]] || return 0; done < <(_oshbx_group harness)
  return 1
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
  local cur="${COMP_WORDS[COMP_CWORD]}" first w i
  local cmds="push pull stop rebuild discard prune setup ls halt diagnose completion plugins"
  local -a words=() before=()
  COMPREPLY=()
  compopt -o filenames
  # The value of the with option or of -w gives a path, which the shell completes.
  case "${COMP_WORDS[COMP_CWORD - 1]:-}" in --with | -w)
    compopt -o default; return
    ;;
  esac
  # The words before the current one, minus the with option or -w and the PATH after each.
  for ((i = 1; i < COMP_CWORD; i++)); do
    case "${before[-1]:-}" in
    --with | -w) unset 'before[-1]' ;;
    *) before+=("${COMP_WORDS[i]}") ;;
    esac
  done
  first="${before[0]:-}"
  if ((COMP_CWORD == 1)); then
    read -r -a words <<<"$cmds -v --version --with -w"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_group harness)
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 0)); then
    # After the pairs, a session starts with another pair or the plugin that runs an agent.
    read -r -a words <<<"--with -w"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_group harness)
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
    stop | rebuild | discard) _oshbx_dirs "$cur" ;;
    setup | ls | halt | diagnose) ;;
    plugins) words=(enable disable harness credential) ;;
    *) _oshbx_is_harness "$first" && _oshbx_dirs "$cur" ;;
    esac
  elif ((${#before[@]} == 2)) && [[ "$first" == pull && "${before[1]}" == --force ]]; then
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 2)) && [[ "$first" == plugins ]]; then
    case "${before[1]}" in harness | credential) words=(default) ;; esac
  elif ((${#before[@]} == 3)) && [[ "$first" == plugins && "${before[2]}" == default ]]; then
    case "${before[1]}" in
    harness | credential) while IFS= read -r w; do words+=("$w"); done < <(_oshbx_group "${before[1]}") ;;
    esac
  fi
  for w in "${words[@]}"; do [[ "$w" == "$cur"* ]] && COMPREPLY+=("$w"); done
}

complete -F _oshbx oshbx
