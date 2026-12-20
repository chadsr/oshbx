#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup_file() {
  real_tools
  world
  sandbox_up
}

@test "state: a link, a FIFO and an executable in a persisted directory come back as plain files, with the modes of a copy" {
  local copy="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep"
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep/sub && echo notes >/sandbox/first-keep/notes
    printf "#!/bin/sh\necho run\n" >/sandbox/first-keep/sub/run && chmod 755 /sandbox/first-keep/sub/run
    ln -s notes /sandbox/first-keep/link && mkfifo /sandbox/first-keep/fifo'
  run oshbx "$REPO" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_file_contains "$copy/notes" '^notes$'
  assert_file_contains "$copy/sub/run" '^echo run$'
  assert_not_exists "$copy/fifo"
  run find "$copy" -type l
  assert_output ''
  assert_equal 600 "$(file_mode "$copy/notes")"
  assert_equal 700 "$(file_mode "$copy/sub")"
  assert_equal 600 "$(file_mode "$copy/sub/run")"
}

@test "state: stop, then a session: the end of the session saves the state, and prune with the state flag removes it" {
  local state="$OSHBX_STATE_DIR/$NAME.state" i
  oshbx "$REPO" stop
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  start_session "$REPO" first "$SCRATCH/first.log"
  FIRST_PID=$!
  export FIRST_PID
  # The session pushes before its agent runs.
  for ((i = 0; i < 90; i++)); do
    in_sandbox test -f up-first && break
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  in_sandbox test -f up-first || {
    cat "$SCRATCH/first.log"
    fail "the agent of the first session made no edit"
  }
  in_sandbox touch go-first
  for ((i = 0; i < 90; i++)); do
    kill -0 "$FIRST_PID" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$FIRST_PID" 2>/dev/null; then
    fail "the first session didn't end"
  fi
  FIRST_PID=""
  assert_file_contains "$state/sandbox/first-keep/notes" '^kept$'
  run oshbx prune --state
  assert_success
  assert_output --partial "==> pruned: $NAME ($TOP)"
  assert_output --partial "==> removed the saved state of $NAME: $state"
  assert_not_exists "$state"
}
