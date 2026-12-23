#!/bin/sh
# shellcheck shell=sh
oshbx_mise() {
  cd "$1" || return 1
  has=
  for f in mise.toml .mise.toml .mise/config.toml .config/mise.toml; do
    [ -f "$f" ] && has=1
  done
  [ "$has" = 1 ] || return 0
  # rsh uses a non-login shell, so source mise.sh explicitly.
  # shellcheck source=image/mise.sh
  [ -r /etc/profile.d/mise.sh ] && . /etc/profile.d/mise.sh
  command -v mise >/dev/null && mise trust && mise install && return 0
  echo "could not install the tools of the repository with mise; run 'mise install' inside the sandbox" >&2
  return 1
}
