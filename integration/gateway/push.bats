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

@test "push: a runtime of devEngines makes pnpm fetch a Node that runs on the sandbox" {
  node_runtime_project
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm node
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  # The script runs with the Node that pnpm fetched, which is another one than the layer brings.
  run in_sandbox sh -c "cd '$TARGET' && pnpm run version"
  assert_success
  # pnpm echoes the command before the script prints.
  assert_output --partial 'v24.24.0'
  refute_output --partial 'v26.15.0'
  # A bare node is the one of the layer.
  run in_sandbox node --version
  assert_output 'v26.15.0'
}
