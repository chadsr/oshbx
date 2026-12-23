#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup() {
  # A dash next to an underscore: the name of the sandbox shows what oshbx makes of it.
  world oshbx-_sandbox-lifecycle
  sandbox_up
}

@test "sandbox-lifecycle: oshbx ls names the sandbox of the checkout" {
  run oshbx "$REPO" ls
  assert_success
  assert_line "$NAME"$'\t'"$TOP"$'\t'
}

@test "sandbox-lifecycle: Name of a sandbox (A dash next to other characters): the gateway lists the sandbox with its name of 19 characters" {
  assert_matches "$NAME" '^oshbx-sandbo-[0-9a-f]{6}$'
  run openshell sandbox list --names
  assert_success
  assert_line "$NAME"
  run oshbx "$REPO" ls
  assert_success
  assert_line "$NAME"$'\t'"$TOP"$'\t'
}

@test "sandbox-lifecycle: discard keeps the saved state" {
  local archive="$OSHBX_STATE_DIR/$NAME.state/sandbox/first-keep.tgz"
  in_sandbox sh -c 'mkdir -p /sandbox/first-keep && echo kept >/sandbox/first-keep/notes'
  oshbx "$REPO" pull
  assert_equal kept "$(saved "$archive" first-keep/notes)"
  oshbx "$REPO" discard
  assert_equal kept "$(saved "$archive" first-keep/notes)"
}
