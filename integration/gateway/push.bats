#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup_file() {
  real_tools
  world
}

@test "push: push syncs the checkout, and the sandbox starts" {
  echo edit >>"$REPO/a"
  run oshbx "$REPO" push
  assert_success
  assert_output --partial "sandbox start: $NAME"
  openshell sandbox start "$NAME"
  run in_sandbox git rev-parse HEAD
  assert_output "$(git -C "$REPO" rev-parse HEAD)"
  run in_sandbox cat a
  assert_output "a"$'\n'"edit"
}
