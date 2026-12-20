#!/usr/bin/env bash
# shellcheck source=../../tests/test_helper.bash
# The suite's helper without common_setup, which puts the mocks first on PATH.
source "$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)/../../tests/test_helper.bash"
# The compute driver, as the CI job names it. The files call the driver through this alone.
DRIVER="${OPENSHELL_COMPUTE_DRIVER:-docker}"

# A file that skipped would pass without running.
real_tools() {
  local mock
  for mock in openshell docker podman pass openspec mise; do
    [[ "$(command -v "$mock")" != "$TESTS_DIR/bin/$mock" ]] || fail "the mock $mock is first on PATH"
  done
  openshell sandbox list -o json >/dev/null 2>&1 || fail "no gateway is registered, or it doesn't answer"
  "$DRIVER" info >/dev/null 2>&1 || fail "$DRIVER doesn't run"
}

# A scratch folder per file. The linked config of OpenShell is how its command finds the gateway.
world() {
  local open_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/openshell"
  # Physical, like the paths oshbx prints, and outside the repository for the mise shims.
  SCRATCH="$(cd -- "$(mktemp -d)" && pwd -P)"
  export SCRATCH
  cd -- "$SCRATCH" || return
  export XDG_CONFIG_HOME="$SCRATCH/config" XDG_STATE_HOME="$SCRATCH/state"
  # The identity and the hooks of the user stay out of the commits.
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@test GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@test
  OSHBX_CFG="$XDG_CONFIG_HOME/oshbx"
  OSHBX_STATE_DIR="$XDG_STATE_HOME/oshbx-sync"
  # The repository is in the directory $1, for a file that needs a name oshbx cleans.
  REPO="$SCRATCH/${1:-repo}" STORE="$SCRATCH/store" PROVIDER=oshbx-real
  export REPO STORE PROVIDER
  mkdir -p -- "$OSHBX_STATE_DIR" "$XDG_CONFIG_HOME"
  ln -s -- "$open_cfg" "$XDG_CONFIG_HOME/openshell"

  git init -q -b main --object-format=sha256 "$REPO"
  # The agent commits with this identity in the sandbox.
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@test
  git -C "$REPO" commit -q --allow-empty -m init
  printf 'a\n' >"$REPO/a"
  printf 'ignored/\n' >"$REPO/.gitignore"
  mkdir "$REPO/ignored"
  printf 'secret\n' >"$REPO/ignored/secret"
  cat >"$REPO/first.sh" <<'SH'
echo first >>a
touch up-first
n=0
while [ ! -f go-first ] && [ "$n" -lt 900 ]; do sleep 0.2; n=$((n + 1)); done
[ -f go-first ]
SH
  cat >"$REPO/second.sh" <<'SH'
n=0
while [ ! -f up-first ] && [ "$n" -lt 150 ]; do sleep 0.2; n=$((n + 1)); done
grep -qx first a
SH
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm files
  git init -q -b main --object-format=sha256 "$STORE"
  printf 's\n' >"$STORE/s"
  git -C "$STORE" add -A
  git -C "$STORE" commit -qm files

  write_plugin first <<'PLUGIN'
oshbx_harness sh first.sh
oshbx_persist /sandbox/first-keep
PLUGIN
  stub_harness second sh second.sh
  # shellcheck disable=SC2016  # the plugin reads the path when it loads
  write_plugin stub <<PLUGIN
stub_checkouts() { printf 'stub\t%s\t/sandbox/stub-store\n' '$STORE'; }
PLUGIN
  local profile="$OSHBX_CFG/plugins/stub/profile.yaml"
  printf 'id: oshbx-real\ndisplay_name: oshbx real\ncredentials: []\nendpoints: []\n' >"$profile"
  printf 'plugins=%s first second stub\nharness=first\n' "$DRIVER" >"$OSHBX_CFG/config"

  TOP="$(git -C "$REPO" rev-parse --show-toplevel)"
  NAME="$(sb_name "$TOP")"
  export TOP NAME
  openshell sandbox list -o json >/dev/null 2>&1 || fail "the command finds no gateway from the scratch folder"
  oshbx "$REPO" setup
  oshbx "$REPO" rebuild
  TARGET="$(sed -n 's/^target=//p' "$OSHBX_STATE_DIR/$NAME.env")"
  export TARGET
}

# A push stops the sandbox at its end.
sandbox_up() {
  oshbx "$REPO" push
  openshell sandbox start "$NAME"
}

# As oshbx calls it, from / and without stdin.
in_sandbox() { (cd -- / && openshell sandbox exec "$NAME" --workdir "$TARGET" -- "$@" </dev/null); }

# awk reads to the end, because the command fails on a closed pipe.
sandbox_phase() { openshell sandbox get "$NAME" | awk '/Phase:/{p = $NF} END{print p}'; }

# A deleted sandbox releases its container a moment later.
containers_gone() {
  local n=0
  while [[ -n "$("$DRIVER" ps -aq --filter "name=$1")" ]]; do
    ((++n < 30)) || return 1
    sleep 1
  done
}

# $! is oshbx itself, and the output goes to $3.
start_session() { (cd -- "$1" && trap - INT && exec bash "$OSHBX" "$2") >"$3" 2>&1 & }

# Fails when the gateway doesn't answer.
leftovers() {
  local sandboxes
  sandboxes="$(openshell sandbox list -o json | jq -r '.sandboxes[]?.name')" || return 1
  grep -qx "$NAME" <<<"$sandboxes" && echo "the sandbox $NAME"
  openshell provider get "$PROVIDER" >/dev/null 2>&1 && echo "the provider $PROVIDER"
  openshell profile describe "$PROVIDER" --global >/dev/null 2>&1 && echo "the profile $PROVIDER"
  return 0
}

teardown_file() {
  local left="" i
  [[ -n "${SCRATCH:-}" ]] || return 0
  # A session still running would write under the scratch folder at its exit.
  if [[ -n "${FIRST_PID:-}" ]]; then
    kill "$FIRST_PID" 2>/dev/null || true
    for ((i = 0; i < 30; i++)); do
      kill -0 "$FIRST_PID" 2>/dev/null || break
      sleep 1
    done
  fi
  if [[ -n "${NAME:-}" ]]; then
    openshell sandbox delete "$NAME" >/dev/null 2>&1 || true
    containers_gone "$NAME" || true
  fi
  if [[ -n "${PROVIDER:-}" ]]; then
    openshell provider delete "$PROVIDER" >/dev/null 2>&1 || true
    openshell profile delete "$PROVIDER" --global >/dev/null 2>&1 || true
  fi
  if [[ -n "${NAME:-}" ]]; then
    left="$(leftovers)" || left="cannot tell what is left: the gateway doesn't answer"
  fi
  # Removed last, because its link is how the command finds the gateway.
  cd -- / || true
  rm -rf -- "$SCRATCH"
  [[ ! -e "$SCRATCH" ]] || left+=" the scratch $SCRATCH"
  [[ -z "$left" ]] || fail "left behind: $left"
}
