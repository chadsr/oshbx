#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

@test "sandbox-volumes: The checkout and the extra checkout are plain directories: the agent moves them, the next pull reports them gone, and the next push puts the trees there again" {
  local dir
  run in_sandbox test -f /sandbox/stub-store/s
  assert_success
  # The checkout moves last, since in_sandbox starts in it.
  for dir in /sandbox/stub-store "$TARGET"; do
    run in_sandbox mv "$dir" "$dir-moved"
    assert_success
  done
  run oshbx "$REPO" pull
  assert_success
  assert_output --partial "$NAME:$TARGET is gone: its unsynced changes are lost"
  assert_output --partial "$NAME:/sandbox/stub-store is gone: its unsynced changes are lost"
  sandbox_up
  run in_sandbox test -f "$TARGET/a"
  assert_success
  run in_sandbox test -f /sandbox/stub-store/s
  assert_success
}

@test "sandbox-volumes: A file that git ignores stays on the host" {
  run in_sandbox test -e "$TARGET/ignored/secret"
  assert_equal 1 "$status"
}

@test "sandbox-volumes: openshell sandbox download fetches a file of the checkout" {
  mkdir "$SCRATCH/downloaded"
  openshell sandbox download "$NAME" "$TARGET/a" "$SCRATCH/downloaded/"
  assert_file_contains "$SCRATCH/downloaded/a" '^a$'
}

@test "sandbox-volumes: A sandbox created again, after a discard, brings back the directory the agent persisted, from its copy on the machine" {
  # No test rebuilds the image: that changes it under the sandboxes of the other tests.
  local archive="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep.tgz"
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  oshbx "$REPO" pull
  assert_file_exists "$archive"
  assert_equal kept "$(saved "$archive" first-keep/notes)"
  oshbx "$REPO" discard
  sandbox_up
  run in_sandbox cat /sandbox/first-keep/notes
  assert_output kept
}
