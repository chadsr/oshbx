# shellcheck shell=bash

_oshbx_agents() {
  local d
  while IFS= read -r d; do [[ "${d##*/}" == .* ]] || printf '%s\n' "${d##*/}"; done < <(compgen -d -- "${1%/}/")
}

_oshbx_is_agent() { [[ "$1" != .* && "$1" != */* && -d "$2/$1" ]]; }

_oshbx_dirs() {
  local p="${1/#\~/"$HOME"}" e
  while IFS= read -r e; do
    [[ "${p##*/}" == .* || "${e##*/}" != .* ]] || continue # hidden only when asked
    [[ "$1" != \~* ]] || e="${e/#"$HOME"/\~}"
    COMPREPLY+=("$e")
  done < <(compgen -d -- "$p")
}

_oshbx() {
  local dir="${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/agents"
  local cur="${COMP_WORDS[COMP_CWORD]}" first="${COMP_WORDS[1]:-}" w
  local cmds="push pull stop rebuild discard prune setup ls halt diagnose completion"
  local -a words=()
  COMPREPLY=()
  compopt -o filenames
  if ((COMP_CWORD == 1)); then
    read -r -a words <<<"$cmds -v --version"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_agents "$dir")
    _oshbx_dirs "$cur"
  elif ((COMP_CWORD == 2)); then
    case "$first" in
    pull)
      words=(--force)
      _oshbx_dirs "$cur"
      ;;
    prune) words=(--volumes) ;;
    completion) words=(bash zsh fish) ;;
    push | stop | rebuild | discard) _oshbx_dirs "$cur" ;;
    setup | ls | halt | diagnose) ;;
    *) _oshbx_is_agent "$first" "$dir" && _oshbx_dirs "$cur" ;;
    esac
  elif ((COMP_CWORD == 3)) && [[ "${COMP_WORDS[2]}" == --force && "$first" == pull ]]; then
    _oshbx_dirs "$cur"
  fi
  for w in "${words[@]}"; do [[ "$w" == "$cur"* ]] && COMPREPLY+=("$w"); done
}

complete -F _oshbx oshbx
