#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup_file() {
  real_tools
  world
  sandbox_up
}

@test "sandbox-volumes: The checkout and the extra checkout are plain directories: the agent moves them, the next pull reports them gone, and the next push puts the trees there again" {
  local dir
  run in_sandbox test -f /sandbox/stub-store/s
  assert_success
  for dir in "$TARGET" /sandbox/stub-store; do
    run in_sandbox mv "$dir" "$dir-moved"
    assert_success
  done
  run oshbx "$REPO" pull
  assert_success
  assert_output --partial "$NAME:$TARGET is gone: its unsynced changes are lost"
  assert_output --partial "$NAME:/sandbox/stub-store is gone: its unsynced changes are lost"
  oshbx "$REPO" push
  run in_sandbox test -f "$TARGET/a"
  assert_success
  run in_sandbox test -f /sandbox/stub-store/s
  assert_success
}

@test "sandbox-volumes: A file that git ignores stays on the host" {
  run in_sandbox test -e "$TARGET/ignored/secret"
  assert_failure
}

@test "sandbox-volumes: openshell sandbox download fetches a file of the checkout" {
  mkdir "$SCRATCH/downloaded"
  openshell sandbox download "$NAME" "$TARGET/a" "$SCRATCH/downloaded/"
  assert_file_contains "$SCRATCH/downloaded/a" '^a$'
}

@test "sandbox-volumes: A second rebuild brings back the directory the agent persisted, from its copy on the machine" {
  local copy="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep"
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  oshbx "$REPO" pull
  assert_file_contains "$copy/notes" '^kept$'
  run oshbx "$REPO" rebuild
  assert_success
  assert_output --partial "replacing $NAME"
  run in_sandbox cat /sandbox/first-keep/notes
  assert_output kept
}
