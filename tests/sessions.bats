#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

wait_for() {
  local i
  for i in $(seq 100); do
    [[ -e "$1" ]] && return 0
    sleep 0.1
  done
  return 1
}
line_of() {
  local i
  for i in "${!lines[@]}"; do
    [[ "${lines[$i]}" == *"$1"* ]] && {
      echo "$i"
      return 0
    }
  done
  echo -1
}
two_agents() {
  ready proj a
  plugins_off a
  stub_harness opencode opencode
  stub_harness claude claude
}
start_session() {
  (cd -- "$1" && bash "$OSHBX" "$2") >"$3" 2>&1 &
  SESSION_PID=$!
}
wait_session() {
  SESSION_STATUS=0
  wait "$1" || SESSION_STATUS=$?
}
# Print a wait of up to 10 seconds for harness_binary, so a failed test doesn't orphan its background session.
# shellcheck disable=SC2016  # the stub runs this
await_go() { printf 'for i in $(seq 200); do [[ -e "%s" ]] && break; sleep 0.05; done\n' "$1"; }

@test "sessions: The sequence of a session (In that order): the hooks run before anything is built, the push ends before the agent starts, and the pull runs after the agent ends" {
  local d="$BATS_TEST_TMPDIR/proj" pre build push agent pull
  ready proj
  write_plugin mine <<'PLUGIN'
mine_session_pre() { log "session_pre ran"; }
mine_push_post() { log "push_post ran"; }
PLUGIN
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo "the agent ran"; echo agent >>"$PWD/a"'
  run oshbx "$d"
  assert_success
  pre="$(line_of 'session_pre ran')"
  build="$(line_of 'image build')"
  push="$(line_of 'push_post ran')"
  agent="$(line_of 'the agent ran')"
  pull="$(line_of 'pull from')"
  ((pre >= 0 && build >= 0 && push >= 0 && agent >= 0 && pull >= 0))
  ((pre < build && build < push && push < agent && agent < pull))
  assert_file_contains "$d/a" agent
}

@test "sessions: The sandbox is brought up to date (A profile changed): the session stops before the sandbox is touched and says to run oshbx setup" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$XDG_CONFIG_HOME/openshell"
  ready proj
  printf 'id: three\n' >"$cfg/profiles/three.yaml"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox delete'
  assert_not_called '^docker build --'
  rm -- "$cfg/profiles/three.yaml"
  printf 'id: one\nenv_vars: [A_KEY]\n' >"$cfg/profiles/one.yaml"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox delete'
}

@test "sessions: The sandbox is brought up to date (No Docker): the session stops and says docker not found" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  eval 'command() { [[ "$1 $2" != "-v docker" ]] || return 1; builtin command "$@"; }'
  export -f command
  run bash -c 'command -v docker'
  assert_failure
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'docker not found'
  assert_not_called 'openshell sandbox create'
}

@test "sessions: The sandbox is brought up to date (No compute driver): the session stops and says podman not found" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off docker
  use_bundled plugin podman
  export MOCK_GATEWAY_DRIVER=podman
  eval 'command() { [[ "$1 $2" != "-v podman" ]] || return 1; builtin command "$@"; }'
  export -f command
  run bash -c 'command -v podman'
  assert_failure
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'podman not found'
  assert_not_called 'openshell sandbox create'
}

@test "sessions: The sandbox is brought up to date (Another compute driver on the gateway): the session stops before the sandbox is touched and names the two and their fix" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  export MOCK_GATEWAY_DRIVER=podman
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'the gateway runs podman, and plugins/docker is for docker: set compute_driver = "docker" in gateway.toml'
  assert_not_called 'openshell sandbox delete'
  assert_not_called '^docker build --'
}

@test "sessions: The sandbox is brought up to date (The gateway does not say): the session goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  export MOCK_GATEWAY_INFO_FAIL=1
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'image build'
}

@test "sessions: Pull at exit (The pull fails at exit): oshbx prints that the work is still in the sandbox, with oshbx pull <dir> to retry with" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a "printf 'dir=%s/gone\ntarget=/sandbox/mine/a\n' \"\$PWD\" >\"$OSHBX_STATE_DIR/$(sb_name "$d").mine-a.env\"" \
    'exit 7'
  run oshbx "$d"
  assert_equal 7 "$status"
  assert_output --partial "ERROR: the work is still in sandbox $(sb_name "$d"): retry with 'oshbx pull $d'"
  assert_output --partial 'its host checkout'
}

@test "sessions: The sync lock (A sync in flight): oshbx stop waits for the lock, and runs once it is free" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  (
    exec 7>"$OSHBX_STATE_DIR/$name.sync.lock"
    flock 7
    sleep 2
  ) &
  local holder=$!
  sleep 0.3
  run oshbx "$d" stop
  assert_success
  wait "$holder"
  assert_file_exists "$OSHBX_TEST_SBOX/$name.stopped"
}

@test "sessions: The sync lock (Held for a minute): oshbx stops and says another command has held the lock for a minute" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  name="$(sb_name "$d")"
  exec 7>"$OSHBX_STATE_DIR/$name.sync.lock"
  flock 7
  harness_binary sleep 'exit 0'
  forget_calls
  run oshbx "$d" stop
  exec 7>&-
  assert_failure
  assert_output --partial "another oshbx command has held this repository's sync lock for a minute"
  assert_not_called 'openshell sandbox stop'
}

@test "sessions: The session lock (A session runs): <sandbox>.claude.<pid>.lock is held for as long as the harness runs, and removed when it ends" {
  local d="$BATS_TEST_TMPDIR/proj" lock="$OSHBX_STATE_DIR/lock-probe" name
  two_agents
  name="$(sb_name "$d")"
  touch "$OSHBX_STATE_DIR/$name.claude.999999.lock"
  PROBE_PREFIX="$OSHBX_STATE_DIR/$name.claude."
  export PROBE_PREFIX PROBE_OUT="$lock"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude '
    shopt -s nullglob
    locks=("${PROBE_PREFIX}"*.lock)
    if ((${#locks[@]} == 1)) && ! (exec 9<"${locks[0]}"; flock -s -n 9); then echo held >"$PROBE_OUT"; else echo "bad:${#locks[@]}" >"$PROBE_OUT"; fi
  '
  run oshbx "$d" claude
  assert_success
  assert_equal held "$(cat "$lock")"
  assert_not_exists "$OSHBX_STATE_DIR/$name.claude.999999.lock"
  run compgen -G "$OSHBX_STATE_DIR/$name.claude.*.lock"
  assert_failure
}

@test "sessions: More than one session of the same harness (The same harness twice): oshbx joins the running sandbox, makes no second upload, and only the last exit stops it" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/first.log" name
  two_agents
  name="$(sb_name "$d")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude '
    if [[ ! -e "$OSHBX_TEST_ROOT/first-up" ]]; then
      echo first >>"$PWD/a"
      touch "$OSHBX_TEST_ROOT/first-up"
      '"$(await_go "$OSHBX_TEST_ROOT/first-go")"'
      [[ -e from-second ]] && touch "$OSHBX_TEST_ROOT/saw-second"
    else
      touch from-second "$OSHBX_TEST_ROOT/second-up"
    fi
  '
  forget_calls
  start_session "$d" claude "$log"
  wait_for "$OSHBX_TEST_ROOT/first-up"
  run oshbx "$d" claude
  assert_success
  assert_output --partial "joining the session of claude on $name"
  assert_output --partial '==> pull from'
  assert_file_contains "$d/a" first
  assert_file_exists "$OSHBX_TEST_ROOT/second-up"
  assert_not_exists "$OSHBX_TEST_SBOX/$name.stopped"
  run grep -c 'openshell sandbox upload .*/upload/proj /sandbox ' "$MOCK_LOG"
  assert_output 1
  # A session that joins refuses a layout change, and stops nothing.
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" claude
  assert_failure
  assert_output --partial 'the sandbox would be replaced'
  assert_output --partial "a session of claude runs on $name"
  assert_not_exists "$OSHBX_TEST_SBOX/$name.stopped"
  touch "$OSHBX_TEST_ROOT/first-go"
  wait_session "$SESSION_PID"
  assert_equal 0 "$SESSION_STATUS"
  assert_file_exists "$OSHBX_TEST_ROOT/saw-second"
  assert_file_exists "$OSHBX_TEST_SBOX/$name.stopped"
  run grep -c '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 1
  run cat "$log"
  refute_output --partial 'ERROR'
}

@test "sessions: oshbx pull runs alongside a session (Work comes back meanwhile): the work of the agent comes back, the sandbox stays up, and the pull at exit brings the rest" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo agent >>"$PWD/a"' '(cd -- "$HOST_DIR" && bash "$HOST_OSHBX" pull)' 'echo more >>"$PWD/a"' \
    'exit 7'
  export HOST_DIR="$d" HOST_OSHBX="$OSHBX"
  run oshbx "$d"
  assert_equal 7 "$status"
  assert_equal 2 "$(grep -c '^==> pull from' <<<"$output")"
  assert_equal "$(printf 'a\nagent\nmore')" "$(cat "$d/a")"
  assert_equal 1 "$(grep -c '^openshell sandbox stop' "$MOCK_LOG")"
}

@test "sessions: Commands refused under a live session (A push under a session): the push stops, nothing is uploaded, and the message names the harness of the session" {
  local d="$BATS_TEST_TMPDIR/proj" cmd out
  local -A ing=([push]=pushing [stop]=stopping [rebuild]=rebuilding [discard]=discarding)
  ready proj a
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'for cmd in push stop rebuild discard; do (cd -- "$HOST_DIR" && bash "$HOST_OSHBX" "$cmd") >"$OSHBX_TEST_ROOT/refused-$cmd" 2>&1; echo "$cmd: $?"; done'
  export HOST_DIR="$d" HOST_OSHBX="$OSHBX"
  forget_calls
  run oshbx "$d"
  assert_success
  out="$output"
  for cmd in push stop rebuild discard; do
    run grep -Fxq "$cmd: 1" <<<"$out"
    assert_success
    run cat "$OSHBX_TEST_ROOT/refused-$cmd"
    assert_output --partial "not ${ing[$cmd]}: a session of a runs on $(sb_name "$d")"
    assert_output --partial 'Only oshbx pull runs alongside a session'
  done
  run grep -c 'openshell sandbox upload .*/upload/proj /sandbox ' "$MOCK_LOG"
  assert_output 1
  run grep -c '^openshell sandbox delete' "$MOCK_LOG"
  assert_output 1
}

@test "sessions: Joining a running sandbox (Side by side): oshbx pulls, makes no upload, and starts the claude harness in the same sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/first.log"
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'echo agent >>"$PWD/a"' 'touch "$OSHBX_TEST_ROOT/opencode-up"' \
    "$(await_go "$OSHBX_TEST_ROOT/opencode-go")" '[[ -e from-claude ]] && touch "$OSHBX_TEST_ROOT/saw-claude"'
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'touch from-claude "$OSHBX_TEST_ROOT/claude-up"'
  start_session "$d" opencode "$log"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  run oshbx "$d" claude
  assert_success
  assert_output --partial "joining the session of opencode on $(sb_name "$d")"
  assert_output --partial '==> pull from'
  assert_file_contains "$d/a" agent
  assert_file_exists "$OSHBX_TEST_ROOT/claude-up"
  run grep -c 'openshell sandbox upload .*/upload/proj /sandbox ' "$MOCK_LOG"
  assert_output 1
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$SESSION_PID"
  assert_equal 0 "$SESSION_STATUS"
  assert_file_exists "$OSHBX_TEST_ROOT/saw-claude"
  run cat "$log"
  refute_output --partial 'ERROR'
}

@test "sessions: Joining a running sandbox (With the with flag): oshbx pulls, starts the claude harness in the same sandbox without sending the path, and says so first" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/first.log"
  two_agents
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'touch "$OSHBX_TEST_ROOT/opencode-up"' "$(await_go "$OSHBX_TEST_ROOT/opencode-go")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude '[[ ! -e .env ]] && touch "$OSHBX_TEST_ROOT/claude-without-env"'
  start_session "$d" opencode "$log"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  forget_calls
  run oshbx "$d" --with .env claude
  assert_success
  assert_output --partial "joining the session of opencode on $(sb_name "$d")"
  assert_output --partial "WARNING: not sent, since this session joins a running sandbox and doesn't upload: $d/.env"
  assert_file_exists "$OSHBX_TEST_ROOT/claude-without-env"
  assert_not_exists "$(sb "$d")/.env"
  assert_not_called 'openshell sandbox upload'
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$SESSION_PID"
  assert_equal 0 "$SESSION_STATUS"
}

@test "sessions: A joining session never rebuilds or replaces (The image changed): oshbx stops, and the message names the session that runs" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/first.log" layer
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'touch "$OSHBX_TEST_ROOT/opencode-up"' "$(await_go "$OSHBX_TEST_ROOT/opencode-go")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'touch "$OSHBX_TEST_ROOT/claude-up"'
  start_session "$d" opencode "$log"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  layer="$OSHBX_CFG/plugins/claude/image"
  mkdir -p -- "$layer"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$layer/Dockerfile"
  trust claude
  forget_calls
  run oshbx "$d" claude
  assert_failure
  assert_output --partial 'the image would be built again'
  assert_output --partial "a session of opencode runs on $(sb_name "$d")"
  assert_output --partial 'A session that joins never rebuilds the image nor replaces the sandbox'
  assert_not_exists "$OSHBX_TEST_ROOT/claude-up"
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox stop'
  rm -rf -- "$layer"
  trust claude
  echo stale >"$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" claude
  assert_failure
  assert_output --partial 'the sandbox would be replaced'
  assert_output --partial 'a session of opencode runs'
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox stop'
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$SESSION_PID"
}

@test "sessions: Joining a running sandbox (A pull that fails): oshbx stops, and the sandbox is not stopped under the session that runs" {
  local d="$BATS_TEST_TMPDIR/proj" name
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'touch "$OSHBX_TEST_ROOT/opencode-up"' "$(await_go "$OSHBX_TEST_ROOT/opencode-go")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'touch "$OSHBX_TEST_ROOT/claude-up"'
  start_session "$d" opencode "$BATS_TEST_TMPDIR/first.log"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  name="$(sb_name "$d")"
  export MOCK_EXEC_FAIL=snap
  forget_calls
  run oshbx "$d" claude
  assert_failure
  assert_output --partial "not joining: the pull failed. Run 'oshbx pull $d' and try again"
  assert_not_exists "$OSHBX_TEST_ROOT/claude-up"
  assert_not_called 'openshell sandbox stop'
  assert_not_called 'openshell sandbox delete'
  assert_not_exists "$OSHBX_TEST_SBOX/$name.stopped"
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$SESSION_PID"
  assert_equal 0 "$SESSION_STATUS"
}

@test "sessions: Leaving (The first to quit): it pulls, and the sandbox stays up" {
  local d="$BATS_TEST_TMPDIR/proj" first second
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'touch "$OSHBX_TEST_ROOT/opencode-up"' 'echo one >>"$PWD/a"' \
    "$(await_go "$OSHBX_TEST_ROOT/opencode-go")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'touch "$OSHBX_TEST_ROOT/claude-up"' "$(await_go "$OSHBX_TEST_ROOT/claude-go")"
  start_session "$d" opencode "$BATS_TEST_TMPDIR/first.log"
  first="$SESSION_PID"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  start_session "$d" claude "$BATS_TEST_TMPDIR/second.log"
  second="$SESSION_PID"
  wait_for "$OSHBX_TEST_ROOT/claude-up"
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$first"
  assert_equal 0 "$SESSION_STATUS"
  assert_file_contains "$d/a" one
  assert_not_exists "$OSHBX_TEST_SBOX/$(sb_name "$d").stopped"
  touch "$OSHBX_TEST_ROOT/claude-go"
  wait_session "$second"
  assert_equal 0 "$SESSION_STATUS"
}

@test "sessions: Leaving (The last to quit): it pulls and stops the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" first second
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'touch "$OSHBX_TEST_ROOT/opencode-up"' "$(await_go "$OSHBX_TEST_ROOT/opencode-go")" \
    'echo one >>"$PWD/a"'
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'touch "$OSHBX_TEST_ROOT/claude-up"' "$(await_go "$OSHBX_TEST_ROOT/claude-go")"
  start_session "$d" opencode "$BATS_TEST_TMPDIR/first.log"
  first="$SESSION_PID"
  wait_for "$OSHBX_TEST_ROOT/opencode-up"
  start_session "$d" claude "$BATS_TEST_TMPDIR/second.log"
  second="$SESSION_PID"
  wait_for "$OSHBX_TEST_ROOT/claude-up"
  touch "$OSHBX_TEST_ROOT/opencode-go"
  wait_session "$first"
  assert_equal 0 "$SESSION_STATUS"
  assert_not_exists "$OSHBX_TEST_SBOX/$(sb_name "$d").stopped"
  touch "$OSHBX_TEST_ROOT/claude-go"
  wait_session "$second"
  assert_equal 0 "$SESSION_STATUS"
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d").stopped"
  assert_file_contains "$d/a" one
  run grep -c '^openshell sandbox stop' "$MOCK_LOG"
  assert_output 1
}

@test "sessions: Switching harnesses (The other harness): a session that starts once the other ended sees every edit made in that session" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'echo opencode >>"$PWD/a"'
  run oshbx "$d" opencode
  assert_success
  assert_file_contains "$d/a" opencode
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'grep -q opencode "$PWD/a" && touch "$OSHBX_TEST_ROOT/claude-saw-it"'
  run oshbx "$d" claude
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/claude-saw-it"
  assert_output --partial '==> sandbox start'
  refute_output --partial 'image build'
  refute_output --partial 'replacing'
}

@test "sessions: A failed start stops the sandbox (The image does not pass its check): no sandbox is left running" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  harness_binary a 'true'
  export MOCK_IMAGE_VERIFY_FAIL=1
  run oshbx "$d"
  assert_failure
  assert_output --partial 'does not run in oshbx-sandbox'
  assert_not_called 'openshell sandbox exec'
  name="$(sb_name "$d")"
  assert_file_exists "$OSHBX_TEST_SBOX/$name.stopped"
  assert_not_called 'openshell sandbox start'
  unset MOCK_IMAGE_VERIFY_FAIL
  export MOCK_SANDBOX_START_FAIL=1
  run oshbx "$d"
  assert_failure
  assert_output --partial 'does not start'
  assert_file_exists "$OSHBX_TEST_SBOX/$name.stopped"
}

@test "sessions: The scratch folder (Writable by others): oshbx stops and says so" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$TMPDIR/oshbx"
  chmod 777 "$TMPDIR/oshbx"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'writable by others'
  chmod 700 "$TMPDIR/oshbx"
  run oshbx "$d" pull
  assert_success
}

@test "sessions: The scratch folder (Removed at exit): the directory is gone when a command ends" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_equal '' "$(ls -A -- "$TMPDIR/oshbx")"
  assert_equal 700 "$(file_mode "$TMPDIR/oshbx")"
  assert_not_exists "$TMPDIR/oshbx/work.keep"
}

@test "sessions: Nothing syncs on its own (An edit on the host during a session): the agent does not see it until a session starts that pushes" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/session.log"
  ready proj b
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'r() { grep -q host-edit "$PWD/b" && echo seen || echo "not seen"; }' 'r; touch "$OSHBX_TEST_ROOT/started"' \
    "$(await_go "$OSHBX_TEST_ROOT/go")" 'r'
  start_session "$d" a "$log"
  wait_for "$OSHBX_TEST_ROOT/started"
  echo host-edit >>"$d/b"
  touch "$OSHBX_TEST_ROOT/go"
  wait_session "$SESSION_PID"
  assert_equal 0 "$SESSION_STATUS"
  assert_equal "$(printf 'not seen\nnot seen')" "$(grep -E '^(not )?seen$' "$log")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'grep -q host-edit "$PWD/b" && touch "$OSHBX_TEST_ROOT/saw-edit"'
  run oshbx "$d"
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/saw-edit"
}

@test "sessions: Pull at exit (The lock is held at exit): the sandbox is left running for the pull that holds the lock, and oshbx names oshbx stop" {
  local d="$BATS_TEST_TMPDIR/proj" name log="$BATS_TEST_TMPDIR/a.log"
  ready proj a
  name="$(sb_name "$d")"
  harness_binary a 'touch started; SECONDS=0; until [[ -e go ]] || ((SECONDS > 15)); do :; done'
  start_session "$d" a "$log"
  wait_for "$OSHBX_TEST_ROOT/proj/started"
  harness_binary sleep 'exit 0'
  exec 7>"$OSHBX_STATE_DIR/$name.sync.lock"
  flock 7
  touch "$OSHBX_TEST_ROOT/proj/go"
  wait_session "$SESSION_PID"
  exec 7>&-
  assert_equal 0 "$SESSION_STATUS"
  assert_file_contains "$log" "ERROR: an oshbx pull of $d has run for over a minute, so the work is still in sandbox $name"
  assert_file_contains "$log" "The sandbox stays running for that pull. Stop it with 'oshbx stop $d' once it has ended"
  assert_not_called 'openshell sandbox stop'
}

@test "sessions: The sync lock (A folder without write access): a command but halt stops at once when it can.t open a lock file, and says so" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # Without the lock files, opening one has to create a new file in the readonly directory.
  rm -f -- "$OSHBX_STATE_DIR"/*.lock
  chmod 500 "$OSHBX_STATE_DIR"
  forget_calls
  run oshbx "$d" pull
  chmod 700 "$OSHBX_STATE_DIR"
  assert_failure
  assert_output --partial "cannot write in $OSHBX_STATE_DIR"
  assert_not_called 'openshell sandbox'
}

@test "sessions: The scratch folder (A relative TMPDIR): the scratch directory is under it, and nothing is left in the repository" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  mkdir -- "$d/scratch"
  run bash -c 'cd -- "$0" && exec env TMPDIR=scratch bash "$1" pull' "$d" "$OSHBX"
  assert_success
  assert_file_contains "$d/a" agent
  assert_dir_exists "$d/scratch/oshbx"
  assert_equal '' "$(ls -A "$d/scratch/oshbx")"
}

@test "sessions: The sequence of a session (A directory the upload does not send): the directory is made in the sandbox, and the agent runs in it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'pwd'
  mkdir "$d/ignored"
  MOCK_UPLOAD_SKIP=ignored run oshbx "$d/ignored"
  assert_success
  assert_output --partial "$OSHBX_TEST_ROOT/proj/ignored"
}

@test "sessions: The scratch folder (Extra checkouts only): a pull with nothing to do for the project leaves no scratch folder behind" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  harness_binary a 'true'
  oshbx "$d"
  declared_store
  oshbx "$d" push
  n="$(sb_name "$d")"
  printf 'dir=%s\ntarget=/sandbox/proj\nbranch=\nhost_head=\nbase_tree=\n' "$(cd -- "$d" && pwd -P)" \
    >"$OSHBX_STATE_DIR/$n.env"
  echo agent >>"$OSHBX_TEST_ROOT/mine-one/s.md"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull (nothing was pushed into'
  assert_file_contains "$BATS_TEST_TMPDIR/store/s.md" agent
  assert_equal '' "$(ls -A -- "$TMPDIR/oshbx")"
}

@test "sessions: The sync lock (The state forgotten): a prune that forgets the state of a sandbox leaves its lock file, and the next command takes the lock as usual" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj a
  name="$(sb_name "$d")"
  listed proj "$d"
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial "==> pruned: $name ($d)"
  assert_not_exists "$OSHBX_STATE_DIR/$name.env"
  assert_file_exists "$OSHBX_STATE_DIR/$name.sync.lock"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "==> sandbox create: $name"
  assert_file_exists "$OSHBX_STATE_DIR/$name.sync.lock"
  run grep -i 'leak' "$MOCK_LOG"
  assert_failure
}

@test "sessions: The sync lock (halt goes on): when it can't open the lock file of one of two sandboxes, halt warns with the remedy, stops the other, and exits with 1" {
  local a="$BATS_TEST_TMPDIR/proj" b="$BATS_TEST_TMPDIR/other" na nb list
  project proj a
  project other b
  na="$(sb_name "$a")"
  nb="$(sb_name "$b")"
  list="$(jq -nc --arg a "$na" --arg b "$nb" \
    '{sandboxes:[{name: $a, annotations:{"oshbx-repo": "proj"}, phase: "Running"}, {name: $b, annotations:{"oshbx-repo": "other"}, phase: "Running"}]}')"
  export MOCK_SANDBOX_LIST="$list"
  # A directory where the lock file of the first sandbox goes: opening it fails.
  rm -f -- "$OSHBX_STATE_DIR/$na.sync.lock"
  mkdir -p -- "$OSHBX_STATE_DIR/$na.sync.lock"
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" halt
  rmdir -- "$OSHBX_STATE_DIR/$na.sync.lock"
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial "WARNING: $na is left running: cannot write in $OSHBX_STATE_DIR (another user owns it, or there is no space left)"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox stop $nb\$"
  assert_not_called "openshell sandbox stop $na"
}
