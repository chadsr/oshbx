#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() {
  world sandbox-policy
  sandbox_up
}

@test "diagnose: The sandbox policy (The policy passes): with a drop-in of the base and one of a plugin, the real CLI lints the policy and a session starts" {
  mkdir -p -- "$OSHBX_CFG/bases/alpine.d"
  cat >"$OSHBX_CFG/bases/alpine.d/10-docs.yaml" <<'YAML'
alpine_docs:
  name: The documentation of the base
  endpoints:
    - host: docs.alpinelinux.org
      port: 443
      protocol: rest
      access: read-only
      enforcement: enforce
YAML
  write_drop_in mise 10-mine.yaml <<'YAML'
mise_mine:
  name: A host of mine
  endpoints:
    - host: mise.example
      port: 443
      protocol: rest
      access: read-only
      enforcement: enforce
YAML
  run oshbx "$REPO" diagnose
  assert_line 'ok    sandbox policy'
  refute_output --partial 'FAIL'
  # The policy changed. The next session replaces the sandbox with it.
  run oshbx "$REPO" once
  assert_success
  assert_output --partial 'policy changed: replacing'
}
