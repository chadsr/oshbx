# shellcheck shell=bash

_oshbx_agents() {
  local d
  while IFS= read -r d; do [[ "${d##*/}" == .* ]] || printf '%s\n' "${d##*/}"; done < <(compgen -d -- "${1%/}/")
}

_oshbx_is_agent() { [[ "$1" != .* && "$1" != */* && -d "$2/$1" ]]; }

_oshbx_dirs() {
  local p="${1/#\~/"$HOME"}" e
  while IFS= read -r e; do
    [[ "${p##*/}" == .* || "${e##*/}" != .* ]] || continue # hidden unless asked for
    [[ "$1" != \~* ]] || e="${e/#"$HOME"/\~}"
    COMPREPLY+=("$e")
  done < <(compgen -d -- "$p")
}

_oshbx() {
  local dir="${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/agents"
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
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_agents "$dir")
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 0)); then
    # After the pairs, a session starts with another pair or an agent. A command word there counts as the usage.
    read -r -a words <<<"--with -w"
    while IFS= read -r w; do words+=("$w"); done < <(_oshbx_agents "$dir")
    _oshbx_dirs "$cur"
  elif ((${#before[@]} == 1)); then
    case "$first" in
    pull)
      words=(--force)
      _oshbx_dirs "$cur"
      ;;
    prune) words=(--volumes) ;;
    completion) words=(bash zsh fish) ;;
    push)
      words=(--with -w)
      _oshbx_dirs "$cur"
      ;;
    stop | rebuild | discard) _oshbx_dirs "$cur" ;;
    setup | ls | halt | diagnose) ;;
    plugins) words=(enable disable) ;;
    *) _oshbx_is_agent "$first" "$dir" && _oshbx_dirs "$cur" ;;
    esac
  elif ((${#before[@]} == 2)) && [[ "$first" == pull && "${before[1]}" == --force ]]; then
    _oshbx_dirs "$cur"
  fi
  for w in "${words[@]}"; do [[ "$w" == "$cur"* ]] && COMPREPLY+=("$w"); done
}

complete -F _oshbx oshbx
