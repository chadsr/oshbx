#!/usr/bin/env bash
# The driver reads the socket of the unit podman.socket, which needs a session the runner doesn't offer.
# The service is started by hand here, and its directory is given to the steps that follow.
set -euo pipefail
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$UID}"
mkdir -p -- "$XDG_RUNTIME_DIR/podman"
echo "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" >>"$GITHUB_ENV"
nohup podman system service --time=0 "unix://$XDG_RUNTIME_DIR/podman/podman.sock" >/tmp/podman-service.log 2>&1 &
for ((i = 0; i < 60; i++)); do
  [[ -S "$XDG_RUNTIME_DIR/podman/podman.sock" ]] && exit 0
  sleep 1
done
cat /tmp/podman-service.log >&2
echo "the API of Podman doesn't listen on $XDG_RUNTIME_DIR/podman/podman.sock" >&2
exit 1
