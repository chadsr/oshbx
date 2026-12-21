#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

# The session of make_sandbox stops it at its end. The push of the test starts it.
setup() {
  world
  make_sandbox
}

@test "push: push syncs the checkout, and the sandbox starts" {
  echo edit >>"$REPO/a"
  run oshbx "$REPO" push
  assert_success
  assert_output --partial "sandbox start: $NAME"
  # The push stops the sandbox at its end.
  openshell sandbox start "$NAME"
  read_target
  run in_sandbox git rev-parse HEAD
  assert_output "$(git -C "$REPO" rev-parse HEAD)"
  run in_sandbox cat a
  assert_output "a"$'\n'"edit"
}
