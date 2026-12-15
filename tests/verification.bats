#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

dev_home="$HOME"

# Run the openshell-policy step script of hk.pkl against the mock openshell binary.
policy_lint_step() {
  local script="$BATS_TEST_TMPDIR/policy-lint" list=""
  printf -v list '%q ' "$@"
  sed -n '/\["openshell-policy"\]/,/^  }$/p' "$ROOT/hk.pkl" | sed '1,/#"""/d; /"""#/,$d' | sed "s|{{files}}|$list|" >"$script"
  (cd -- "$ROOT" && bash "$script")
}

@test "verification: The policy files are linted (A fragment that is not valid): a base's policy goes to the lint as it is, a network.yaml wrapped, and a lint that refuses fails the step" {
  assert_file_matches "$ROOT/hk.pkl" 'glob = List\("bases/\*/policy\.yaml", "agents/\*/network\.yaml", "plugins/\*/network\.yaml"\)'
  rm -f -- "$(assembled_policy)"
  policy_lint_step bases/alpine/policy.yaml
  run cmp -- "$(assembled_policy)" "$ROOT/bases/alpine/policy.yaml"
  assert_success
  rm -f -- "$(assembled_policy)"
  policy_lint_step agents/claude/network.yaml
  {
    printf 'version: 1\nnetwork_policies:\n'
    cat "$ROOT/agents/claude/network.yaml"
  } >"$BATS_TEST_TMPDIR/wrapped.yaml"
  run cmp -- "$(assembled_policy)" "$BATS_TEST_TMPDIR/wrapped.yaml"
  assert_success
  export MOCK_POLICY_LINT_FAIL='not valid'
  run policy_lint_step bases/alpine/policy.yaml
  assert_failure
  run policy_lint_step agents/claude/network.yaml
  assert_failure
}

@test "verification: The test suite (It runs): one test file exists per specification" {
  local spec
  run bash -c 'find "$1" -mindepth 1 -maxdepth 1 -type d \! -name ".*" | sed "s|^.*/||"' _ "$ROOT/openspec/specs"
  ((${#lines[@]} > 0))
  for spec in "${lines[@]}"; do assert_file_exists "$TESTS_DIR/$spec.bats"; done
}

@test "verification: Every external tool is a mock (The mocks come first): each is the first of its name on PATH, and logs what it is called for" {
  local mock
  for mock in openshell docker pass openspec mise; do
    run command -v "$mock"
    assert_output "$TESTS_DIR/bin/$mock"
  done
  openshell sandbox list -o json
  docker info
  pass show x
  MOCK_OPENSPEC_OUT='{}' openspec context --json
  mise trust
  assert_file_matches "$MOCK_LOG" '^openshell sandbox list'
  assert_file_matches "$MOCK_LOG" '^docker info$'
  assert_file_matches "$MOCK_LOG" '^pass show x$'
  assert_file_matches "$MOCK_LOG" '^openspec context --json$'
  assert_file_matches "$MOCK_LOG" '^mise trust$'
}

@test "verification: The tests touch nothing of the developer (A test writes state): it lands under the folders of the test, away from the developer's" {
  local d="$BATS_TEST_TMPDIR/proj" v
  for v in HOME XDG_CONFIG_HOME XDG_STATE_HOME TMPDIR; do
    [[ "${!v}" == "$BATS_TEST_TMPDIR"/* ]]
  done
  [[ "$HOME" != "$dev_home" && "$XDG_STATE_HOME" != "${dev_home}/.local/state" ]]
  ready proj
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  [[ "$OSHBX_STATE_DIR" == "$XDG_STATE_HOME"/* ]]
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  [[ "$OSHBX_TEST_ROOT" == "$BATS_TEST_TMPDIR"/* ]]
  [[ -d "$TMPDIR/oshbx" ]]
}

@test "verification: A test chooses what is on (An agent in a test): use_bundled turns that agent on, and nothing else" {
  local cfg="$OSHBX_CFG"
  configured proj
  use_bundled agent opencode
  run bash -c 'find "$1" -mindepth 1 -maxdepth 2 \! -name ".*" | cut -c "$(( ${#1} + 2 ))-"' _ "$cfg"
  assert_output "$(printf 'agents\nagents/opencode')"
  [[ ! -e "$cfg/plugins" && ! -e "$cfg/bases" ]]
}
