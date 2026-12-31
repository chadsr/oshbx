#!/usr/bin/env bash
# shellcheck source=../../tests/test_helper.bash
# The helper of the suite, without common_setup, which puts the mocks first on PATH.
source "$(cd -- "${BASH_SOURCE[0]%/*}" && pwd)/../../tests/test_helper.bash"
# The compute driver, as the CI job names it. The files call the driver through this variable alone.
DRIVER="${OPENSHELL_COMPUTE_DRIVER:-docker}"
# The tests inherit the config folder that the world of setup_file exports.
export OPEN_CFG="${OPEN_CFG:-${XDG_CONFIG_HOME:-$HOME/.config}/openshell}"

# A file that skipped would pass without running.
real_tools() {
  local mock
  for mock in openshell docker podman pass openspec mise uv pnpm npm; do
    [[ "$(command -v "$mock")" != "$TESTS_DIR/bin/$mock" ]] || fail "the mock $mock is first on PATH"
  done
  openshell sandbox list -o json >/dev/null 2>&1 || fail "no gateway is registered, or it doesn't answer"
  "$DRIVER" info >/dev/null 2>&1 || fail "$DRIVER doesn't run"
}

# The image is built once per run, in a world that is removed at once.
setup_file() {
  real_tools
  world || {
    local rc=$?
    teardown
    return "$rc"
  }
  teardown
}

# A world and a sandbox of its own per test, so that the tests run in parallel.
setup() {
  world
  sandbox_up
}

# A scratch folder per test. The linked config of OpenShell is how its command finds the gateway.
world() {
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
  # Each test has a provider of its own, so that the tests run in parallel.
  REPO="$SCRATCH/${1:-repo}" STORE="$SCRATCH/store"
  PROVIDER="oshbx-real-${BATS_TEST_FILENAME##*/}"
  # bats numbers setup_file -1, and the build world takes the 0.
  PROVIDER="${PROVIDER%.bats}-$((${BATS_TEST_NUMBER:-0} < 0 ? 0 : BATS_TEST_NUMBER))"
  mkdir -p -- "$OSHBX_STATE_DIR" "$XDG_CONFIG_HOME"
  ln -s -- "$OPEN_CFG" "$XDG_CONFIG_HOME/openshell"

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

  printf 'harness sh first.sh\npersist /sandbox/first-keep\n' | write_conf first
  stub_harness second sh second.sh
  stub_harness once true
  # shellcheck disable=SC2016  # the plugin reads the path when it loads
  write_plugin stub <<PLUGIN
stub_checkouts() { printf 'stub\t%s\t/sandbox/stub-store\n' '$STORE'; }
PLUGIN
  local profile="$OSHBX_CFG/plugins/stub/profile.yaml"
  printf 'id: %s\ndisplay_name: oshbx real\ncredentials: []\nendpoints: []\n' "$PROVIDER" >"$profile"
  # The plugins mise, uv, pnpm and npm are on in every world, so one image serves the files that check their caches.
  printf 'plugins=%s first second once stub mise uv pnpm npm\nharness=first\n' "$DRIVER" >"$OSHBX_CFG/config"
  local name
  for name in first second once stub; do trust "$name"; done

  TOP="$(git -C "$REPO" rev-parse --show-toplevel)"
  NAME="$(sb_name "$TOP")"
  openshell sandbox list -o json >/dev/null 2>&1 || fail "the command finds no gateway from the scratch folder"
  oshbx "$REPO" setup || fail "oshbx setup failed in $REPO"
  # The image is built once per run, since a rebuild changes it under the sandboxes that exist.
  # The child has no function of this shell, so it runs the script by its path.
  flock "${TMPDIR:-/tmp}/oshbx-gateway-$UID.lock" \
    bash -c '[[ -e "$3" ]] && exit 0; cd -- "$2" && bash "$1" rebuild && touch "$3"' oshbx "$OSHBX" "$REPO" \
    "${BATS_RUN_TMPDIR:?}/image" ||
    fail "the image doesn't build, or the first sandbox isn't created"
}

# The repository gets a package.json with the lockfile of npm, for one package of the registry.
npm_project() {
  cat >"$REPO/package.json" <<'JSON'
{
  "name": "proj",
  "version": "1.0.0",
  "dependencies": {
    "ms": "2.1.3"
  }
}
JSON
  cat >"$REPO/package-lock.json" <<'JSON'
{
  "name": "proj",
  "version": "1.0.0",
  "lockfileVersion": 3,
  "requires": true,
  "packages": {
    "": {
      "name": "proj",
      "version": "1.0.0",
      "dependencies": {
        "ms": "2.1.3"
      }
    },
    "node_modules/ms": {
      "version": "2.1.3",
      "resolved": "https://registry.npmjs.org/ms/-/ms-2.1.3.tgz",
      "integrity": "sha512-6FlzubTLZG3J2a/NVCAleEhjzq5oxgHyaCU9yYXvcLsvoVaHJq/s5xXI6/XXP6tz7R9xAOtHnSO/tXtF3WRTlA==",
      "license": "MIT"
    }
  }
}
JSON
}

# The repository gets a package.json with the lockfile of pnpm, for the same package.
# Its script prints the version of the Node that pnpm run uses.
pnpm_project() {
  cat >"$REPO/package.json" <<'JSON'
{
  "name": "proj",
  "version": "1.0.0",
  "scripts": {
    "version": "node --version"
  },
  "dependencies": {
    "ms": "2.1.3"
  }
}
JSON
  cat >"$REPO/pnpm-lock.yaml" <<'YAML'
lockfileVersion: '9.0'

settings:
  autoInstallPeers: true
  excludeLinksFromLockfile: false

importers:

  .:
    dependencies:
      ms:
        specifier: 2.1.3
        version: 2.1.3

packages:

  ms@2.1.3:
    resolution:
      integrity: sha512-6FlzubTLZG3J2a/NVCAleEhjzq5oxgHyaCU9yYXvcLsvoVaHJq/s5xXI6/XXP6tz7R9xAOtHnSO/tXtF3WRTlA==

snapshots:

  ms@2.1.3: {}
YAML
}

# The repository gets a package.json whose devEngines names Node 24, which pnpm fetches and pnpm run uses.
# It also gets the lockfile pnpm writes, with only the build of Node for linux-x64-musl, the one that the sandbox takes.
node_runtime_project() {
  cat >"$REPO/package.json" <<'JSON'
{
  "name": "proj",
  "version": "1.0.0",
  "devEngines": {
    "runtime": { "name": "node", "version": "24", "onFail": "download" }
  },
  "scripts": {
    "version": "node --version"
  },
  "dependencies": {
    "ms": "2.1.3"
  }
}
JSON

  cat >"$REPO/pnpm-lock.yaml" <<'YAML'
lockfileVersion: '9.0'

settings:
  autoInstallPeers: true
  excludeLinksFromLockfile: false

importers:

  .:
    dependencies:
      ms:
        specifier: 2.1.3
        version: 2.1.3
    devDependencies:
      node:
        specifier: runtime:24
        version: runtime:24.24.0

packages:

  ms@2.1.3:
    resolution:
      integrity: sha512-6FlzubTLZG3J2a/NVCAleEhjzq5oxgHyaCU9yYXvcLsvoVaHJq/s5xXI6/XXP6tz7R9xAOtHnSO/tXtF3WRTlA==

  node@runtime:24.24.0:
    resolution:
      type: variations
      variants:
        - resolution:
            archive: tarball
            bin:
              node: bin/node
            integrity: sha256-0ZJdbmMaIYK0mCsP1pTk6KWu3uPa4myC1fR7E6zGFrY=
            type: binary
            url: https://nodejs.org/download/release/v24.24.0/node-v24.24.0-linux-x64-musl.tar.gz
          targets:
            - cpu: x64
              os: linux
              libc: musl

    version: 24.24.0
    hasBin: true

snapshots:

  ms@2.1.3: {}

  node@runtime:24.24.0: {}
YAML
}

# The repository gets a pyproject.toml with the lockfile of uv, for a project without dependencies.
# Its install makes uv manage a Python, which is a build for musl.
uv_project() {
  cat >"$REPO/pyproject.toml" <<'TOML'
[project]
name = "proj"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = []
TOML
  cat >"$REPO/uv.lock" <<'TOML'
version = 1
revision = 5
requires-python = ">=3.12"

[[package]]
name = "proj"
version = "0.1.0"
source = { virtual = "." }
TOML
}

# The directory of the checkout in the sandbox, as oshbx wrote it down.
read_target() { TARGET="$(sed -n 's/^target=//p' "$OSHBX_STATE_DIR/$NAME.env")"; }

# A session creates the sandbox, and this one ends at once: its plugin runs true.
make_sandbox() { oshbx "$REPO" once; }

# The session stopped the sandbox at its end.
sandbox_up() {
  make_sandbox
  openshell sandbox start "$NAME"
  read_target
}

# The first session pushes and keeps the sandbox up, until go-first exists.
first_session() {
  local i
  start_session "$REPO" first "$SCRATCH/first.log"
  FIRST_PID=$!
  for ((i = 0; i < 90; i++)); do
    in_sandbox test -f up-first && break
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  read_target
  in_sandbox test -f up-first || {
    cat "$SCRATCH/first.log"
    fail "the agent of the first session made no edit"
  }
}

# As oshbx calls it, from / and without stdin.
in_sandbox() { (cd -- / && openshell sandbox exec "$NAME" --workdir "$TARGET" -- "$@" </dev/null); }

# awk reads to the end, because the command fails on a closed pipe.
sandbox_phase() { openshell sandbox get "$NAME" | awk '/Phase:/{p = $NF} END{print p}'; }

# A deleted sandbox frees its container a moment after the delete.
containers_gone() {
  local n=0
  while [[ -n "$("$DRIVER" ps -aq --filter "name=$1")" ]]; do
    ((++n < 30)) || return 1
    sleep 1
  done
}

# True while the gateway still lists the sandbox $1.
gateway_lists() { openshell sandbox list --names | grep -qx "$1"; }

# $! is oshbx itself, and the output goes to $3.
start_session() { (cd -- "$1" && trap - INT && exec bash "$OSHBX" "$2") >"$3" 2>&1 & }

# Fails when the gateway doesn't answer.
leftovers() {
  local sandboxes volumes
  sandboxes="$(openshell sandbox list -o json | jq -r '.sandboxes[]?.name')" || return 1
  grep -qx "$NAME" <<<"$sandboxes" && echo "the sandbox $NAME"
  volumes="$("$DRIVER" volume ls -q --filter "name=$NAME" 2>/dev/null)" &&
    [[ -n "$volumes" ]] && echo "the volumes $(tr '\n' ' ' <<<"$volumes")"
  openshell provider get "$PROVIDER" >/dev/null 2>&1 && echo "the provider $PROVIDER"
  openshell profile describe "$PROVIDER" --global >/dev/null 2>&1 && echo "the profile $PROVIDER"
  return 0
}

# This removes the world. A file that starts something of its own overrides teardown and calls this last.
teardown_world() {
  local left="" del="" containers="" i
  [[ -n "${SCRATCH:-}" ]] || return 0
  # A session still running would write under the scratch folder at its exit.
  # Its agent ends on go-first, and the session pulls and stops before it goes.
  if [[ -n "${FIRST_PID:-}" ]]; then
    in_sandbox touch go-first || true
    for ((i = 0; i < 30; i++)); do
      kill -0 "$FIRST_PID" 2>/dev/null || break
      sleep 1
    done
    kill "$FIRST_PID" 2>/dev/null || true
  fi
  if [[ -n "${NAME:-}" ]]; then
    # The gateway needs a moment at times, as after a creation cut short.
    for ((i = 0; i < 10; i++)); do
      gateway_lists "$NAME" || break
      del="$(openshell sandbox delete "$NAME" 2>&1)" || true
      sleep 1
    done
    containers_gone "$NAME" || containers="the containers of $NAME"
  fi
  if [[ -n "${PROVIDER:-}" ]]; then
    openshell provider delete "$PROVIDER" >/dev/null 2>&1 || true
    openshell profile delete "$PROVIDER" --global >/dev/null 2>&1 || true
  fi
  if [[ -n "${NAME:-}" ]]; then
    left="$(leftovers)" || left="cannot tell what is left: the gateway doesn't answer"
  fi
  left="$containers${left:+ $left}"
  # Removed last, because its link is how the command finds the gateway.
  cd -- / || true
  rm -rf -- "$SCRATCH"
  [[ ! -e "$SCRATCH" ]] || left+=" the scratch $SCRATCH"
  [[ -z "$left" ]] || fail "left behind: $left"$'\n'"sandbox delete said: ${del:-nothing}"
}

# Each test ends with its world gone, unless the file overrides this and calls teardown_world last.
teardown() { teardown_world; }
