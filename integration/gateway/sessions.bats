#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup_file() {
  local i
  real_tools
  world
  start_session "$REPO" first "$SCRATCH/first.log"
  FIRST_PID=$!
  export FIRST_PID
  # The first session pushes before its agent runs.
  for ((i = 0; i < 90; i++)); do
    in_sandbox test -f up-first && break
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  in_sandbox test -f up-first || {
    cat "$SCRATCH/first.log"
    fail "the agent of the first session made no edit"
  }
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
  local i
  kill -0 "$FIRST_PID" || {
    cat "$SCRATCH/first.log"
    fail "the first session ended before go-first"
  }
  run sandbox_phase
  assert_output "Ready"
  in_sandbox touch go-first
  for ((i = 0; i < 90; i++)); do
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$FIRST_PID" 2>/dev/null; then fail "the first session didn't end"; fi
  run sandbox_phase
  assert_output "Stopped"
  assert_file_contains "$REPO/a" '^first$'
}
