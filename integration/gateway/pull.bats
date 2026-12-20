#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'

setup_file() {
  real_tools
  world
  sandbox_up
}

@test "pull: pull brings back the commit the agent made in the sandbox" {
  run in_sandbox sh -c 'echo agent >>a && git commit -qam "agent: a"'
  assert_success
  run oshbx "$REPO" pull
  assert_success
  assert_file_contains "$REPO/a" '^agent$'
  run git -C "$REPO" log -1 --format=%s
  assert_output "agent: a"
}
