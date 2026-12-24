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

@test "push: a use-node-version of pnpm fetches a Node that runs on the sandbox" {
  local node=22.20.0
  pnpm_project
  # pnpm 12 reads the camelCase name alone: the kebab-case one is ignored with a warning.
  printf 'nodeVersion: %s\n' "$node" >"$REPO/pnpm-workspace.yaml"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm node
  run oshbx "$REPO" push
  assert_success
  openshell sandbox start "$NAME"
  read_target
  # The script runs with the Node that pnpm fetched, which is another one than the layer brings.
  run in_sandbox sh -c "cd '$TARGET' && pnpm run version"
  assert_success
  assert_output --partial "v$node"
  refute_output --partial 'v26.15.0'
  # A bare node is the one of the layer.
  run in_sandbox node --version
  assert_output 'v26.15.0'
  # pnpm keeps the Node it fetched below the directory the plugin caches.
  run in_sandbox sh -c 'ls /sandbox/.local/share/pnpm/nodejs'
  assert_output --partial "$node"
}
