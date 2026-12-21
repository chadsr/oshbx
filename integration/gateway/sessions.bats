#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup() {
  world
  first_session
}

@test "sessions: A session that joins shares the sandbox of the one that runs" {
  run oshbx "$REPO" second
  assert_success
  assert_output --partial "joining the session of first on $NAME"
  kill -0 "$FIRST_PID" || {
    cat "$SCRATCH/first.log"
    fail "the first session ended under the second"
  }
  run sandbox_phase
  assert_output "Ready"
}

@test "sessions: The last exit stops the sandbox" {
  local i pid
  # The second session ends first, and the sandbox stays up for the first.
  start_session "$REPO" second "$SCRATCH/second.log"
  pid=$!
  for ((i = 0; i < 90; i++)); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$pid" 2>/dev/null; then
    cat "$SCRATCH/second.log"
    fail "the second session didn't end"
  fi
  # A join that oshbx refuses ends the session at once, with an error.
  wait "$pid" || {
    cat "$SCRATCH/second.log"
    fail "the second session failed"
  }
  run sandbox_phase
  assert_output "Ready"
  in_sandbox touch go-first
  for ((i = 0; i < 90; i++)); do
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$FIRST_PID" 2>/dev/null; then fail "the first session didn't end"; fi
  FIRST_PID=""
  run sandbox_phase
  assert_output "Stopped"
  assert_file_contains "$REPO/a" '^first$'
}
