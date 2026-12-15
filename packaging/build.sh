#!/usr/bin/env bash
# Stage the tree of the tag for nFPM (`stage`), and check an installed package (`check [version]`).
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tree=/usr/share/oshbx

die() {
  echo "ERROR: $*" >&2
  exit 1
}

# What bash offers for the first word after oshbx, loaded by bash-completion the way a Tab does.
bash_offers() {
  bash --norc --noprofile -c '
    . /usr/share/bash-completion/bash_completion
    COMP_WORDS=(oshbx "") COMP_CWORD=1 COMP_LINE="oshbx " COMP_POINT=7
    if declare -F _comp_load >/dev/null; then _comp_load oshbx; else _completion_loader oshbx; fi 2>/dev/null
    read -r -a registered < <(complete -p oshbx)
    "${registered[2]}" 2>/dev/null
    printf "%s\n" "${COMPREPLY[@]}"'
}

# What zsh lists for the first word after oshbx, read from a pseudo-terminal, as the test suite of zsh does.
zsh_offers() {
  timeout 30 zsh -f <<'EOF' 2>&1 | sed 's/\x1b\[[0-9?;]*[a-zA-Z]//g'
export PS1='<PROMPT>'
zmodload zsh/zpty || exit
zpty z zsh -f +Z
zpty -r -m z log '*<PROMPT>*'
zpty -w z 'stty columns 200 rows 50; TERM=vt100; setopt zle; autoload -Uz compinit; compinit -D -u'
zpty -r -m z log '*<PROMPT>*'
zpty -n -w z $'oshbx \t'
zpty -r -m z log '*<PROMPT>*'
zpty -d z
print -r -- $log
EOF
}

# A shell ($1) must offer each command of oshbx as a word of what it offered ($2).
offers() {
  local c
  for c in "${commands[@]}"; do
    grep -qw -- "$c" <<<"$2" || die "$1 does not offer '$c'. It offers:"$'\n'"$2"
  done
}

case "${1:-}" in
stage)
  tag="$(git -C "$root" describe --tags --exact-match HEAD 2>/dev/null || true)"
  [[ -z "$tag" || "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "tag '$tag' is not of the form vX.Y.Z"
  version="${tag#v}"
  rm -rf "$root/packaging/stage"
  mkdir -p "$root/packaging/stage"
  git -C "$root" archive HEAD | tar -x -C "$root/packaging/stage"
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then echo "version=${version:-0.0.0}" >>"$GITHUB_OUTPUT"; fi
  ;;
check)
  version="${2:-}"
  want_link() {
    [[ "$(readlink -f "$1")" == "$tree/$2" ]] || die "$1 does not lead to $tree/$2"
  }
  want_link /usr/bin/oshbx oshbx
  want_link /usr/share/bash-completion/completions/oshbx completions/oshbx.bash
  want_link /usr/share/zsh/site-functions/_oshbx completions/_oshbx
  want_link /usr/share/fish/vendor_completions.d/oshbx.fish completions/oshbx.fish
  got="$(oshbx --version)" || die "oshbx --version exited with status $?"
  [[ "$got" == "oshbx "?* && (-z "$version" || "$got" == "oshbx $version") ]] ||
    die "oshbx --version printed '$got', not 'oshbx ${version:-<tag>}'"

  # An empty folder and no configuration leave the shells nothing else to offer.
  cd "$(mktemp -d)"
  export XDG_CONFIG_HOME="$PWD/config"
  mkdir "$XDG_CONFIG_HOME"
  read -r -a commands <<<"$(sed -n 's/^COMMANDS="\(.*\)"$/\1/p' "$tree/oshbx")"
  ((${#commands[@]})) || die "no command found in $tree/oshbx"
  offers bash "$(bash_offers)"
  offers zsh "$(zsh_offers)"
  offers fish "$(fish --no-config -c 'complete --do-complete="oshbx "')"
  ;;
*)
  die "usage: build.sh stage | build.sh check [version]"
  ;;
esac
