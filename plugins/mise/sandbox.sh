#!/bin/sh
# shellcheck shell=sh
oshbx_mise() {
  cd "$1" || return 1
  has=
  for f in mise.toml .mise.toml .mise/config.toml .config/mise.toml; do
    [ -f "$f" ] && has=1
  done
  [ "$has" = 1 ] || return 0
  # rsh runs a non-login shell, so source mise.sh here.
  # shellcheck source=image/mise.sh
  [ -r /etc/profile.d/mise.sh ] && . /etc/profile.d/mise.sh
  command -v mise >/dev/null && mise trust && mise_install_changed && return 0
  echo "could not install the tools of the repository with mise; run 'mise install' inside the sandbox" >&2
  return 1
}

# mise install runs when a config file or the lock file changed since the last install in this sandbox. The record
# of that install is beside the cache, and a new sandbox brings back the cache without it.
mise_install_changed() {
  record=/sandbox/.local/share/mise/.oshbx-inputs
  inputs="$(cksum mise.toml .mise.toml .mise/config.toml .config/mise.toml mise.lock 2>/dev/null || :)"
  if [ "$inputs" = "$(cat "$record" 2>/dev/null)" ]; then return 0; fi
  mise install || return 1
  mkdir -p "${record%/*}" && printf '%s\n' "$inputs" >"$record"
}
