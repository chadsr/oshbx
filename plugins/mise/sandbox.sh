#!/bin/sh
# shellcheck shell=sh
oshbx_mise() {
  cd "$1" || return 1
  # rsh uses a non-login shell, so source mise.sh explicitly.
  # shellcheck source=image/mise.sh
  [ -r /etc/profile.d/mise.sh ] && . /etc/profile.d/mise.sh
  command -v mise >/dev/null && mise trust && mise install
}
