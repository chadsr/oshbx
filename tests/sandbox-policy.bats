#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

fragment() {
  mkdir -p -- "$OSHBX_CFG/$1s/$2"
  printf '  %s_api:\n    name: the rules of %s\n' "$2" "$2" >"$OSHBX_CFG/$1s/$2/network.yaml"
}
linted_policy_is_created() {
  local p
  p="$(sed -n 's/^openshell policy lint //p' "$MOCK_LOG")"
  [[ -n "$p" ]]
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create .*--policy $p "
}

@test "sandbox-policy: Assembly at each start (Two bring rules): the assembled policy holds the base's static half, then the entries of opencode, then those of mise" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(cat -- "$base")" "$(cat "$(assembled_policy)")"
  linted_policy_is_created
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent aaa
  stub_agent opencode
  write_plugin pass </dev/null
  write_plugin mise </dev/null
  write_plugin zz </dev/null
  fragment agent aaa
  fragment agent opencode
  fragment plugin mise
  fragment plugin zz
  printf 'agent=opencode\n' >"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(
    cat -- "$base"
    printf 'network_policies:\n'
    cat "$OSHBX_CFG/agents/aaa/network.yaml" "$OSHBX_CFG/agents/opencode/network.yaml" \
      "$OSHBX_CFG/plugins/mise/network.yaml" "$OSHBX_CFG/plugins/zz/network.yaml"
  )" "$(cat "$(assembled_policy)")"
  linted_policy_is_created
  run grep pass "$(assembled_policy)"
  assert_failure
}

@test "sandbox-policy: Form of a network fragment (A fragment of the mise plugin): each key of the mise plugin's network.yaml starts with mise_" {
  local f="$ROOT/plugins/mise/network.yaml" keys
  keys="$(grep -E '^  [A-Za-z0-9_-]+:' "$f")"
  [[ -n "$keys" ]]
  run grep -v -E '^  mise_[A-Za-z0-9_]+:$' <<<"$keys"
  assert_failure
  assert_output ''
}

@test "sandbox-policy: No middlewares in a fragment (A middleware declared): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/network.yaml"
  ready proj
  write_plugin mine </dev/null
  printf 'network_middlewares:\n  - name: mine\n' >"$f"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$f declares network middlewares, which a fragment cannot."
  assert_output --partial 'Take its network_middlewares line out'
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox create'
  assert_not_called 'openshell sandbox delete'
  printf '  mine_api:\n    # network_middlewares: no\n    network_middlewares: none\n' >"$f"
  run oshbx "$d" rebuild
  assert_success
}

@test "sandbox-policy: A key that appears twice (Two plugins, one key): oshbx stops and names the two files" {
  local d="$BATS_TEST_TMPDIR/proj" a z
  local p="$OSHBX_CFG/plugins"
  a="$p/aaa/network.yaml"
  z="$p/zzz/network.yaml"
  ready proj
  write_plugin aaa </dev/null
  write_plugin zzz </dev/null
  printf '  tools_download:\n    name: the tools\n' >"$a"
  printf '  tools_download:\n    name: the same tools\n    endpoints:\n      - host: example.com\n' >"$z"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the key tools_download is in two network fragments: $a and $z."
  assert_output --partial 'Rename it in one of them'
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox create'
  sed -i 's/^  tools_download:/  zzz_tools_download:/' "$z"
  run oshbx "$d" rebuild
  assert_success
}

@test "sandbox-policy: The static half alone in the base (Rules in the base): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  printf 'network_policies:\n  mine:\n    name: rules in the base\n' >>"$base"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$base holds network_policies: the policy.yaml of a base is the static half only."
  assert_output --partial 'Move its rules into the network.yaml of an agent or a plugin'
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox create'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-policy: Landlock is a hard requirement (The base): the policy.yaml of the base oshbx ships makes landlock.compatibility a hard requirement" {
  local base
  for base in "$ROOT"/bases/*/policy.yaml; do
    run awk '/^landlock:/{l = 1; next} /^[^[:space:]#]/{l = 0}
            l && /^  compatibility: hard_requirement[[:space:]]*(#.*)?$/{ok = 1} END{exit !ok}' "$base"
    assert_success
  done
}

@test "sandbox-policy: Read-only mounts join the policy (A read-only mount): /mnt/tools is in the assembled policy's read_only list, once" {
  local d="$BATS_TEST_TMPDIR/proj" ro='^  read_only: \[/bin, /usr, /lib, /etc, /proc, /var/log, /dev/urandom'
  ready proj
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/tools\]\$"
  write_plugin later <<'PLUGIN'
oshbx_mount more-tools /mnt/later ro
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/later, /mnt/tools\]\$"
  write_plugin last <<'PLUGIN'
oshbx_mount data /mnt/data
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/later, /mnt/tools\]\$"
  assert_file_matches "$(assembled_policy)" '^  read_write: \[/tmp, /dev/null\]$'
}

@test "sandbox-policy: Read-only mounts join the policy (A list that cannot be extended): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  cat >"$base" <<'YAML'
filesystem_policy:
  include_workdir: true
  read_only:
    - /bin
    - /usr
  read_write: [/tmp, /dev/null]
landlock:
  compatibility: hard_requirement
version: 1
YAML
  run oshbx "$d" rebuild
  assert_success
  write_plugin mine <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools ro
PLUGIN
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$base does not write read_only as a list on one line, and a volume is mounted read-only: oshbx adds its target to that list."
  assert_output --partial "Write the list on one line in the base's policy.yaml"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: Linted before creation (The assembled policy is not valid): oshbx stops with what the lint printed, and no sandbox is created" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  export MOCK_POLICY_LINT_FAIL='network_policies.mine_api.endpoints: unknown field "hosts"'
  write_plugin mine </dev/null
  printf '  mine_api:\n    endpoints:\n      - hosts: example.com\n' >"$OSHBX_CFG/plugins/mine/network.yaml"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mock openshell: the policy is not valid: network_policies.mine_api.endpoints: unknown field "hosts"'
  assert_output --partial "the policy assembled for $(sb_name "$d") does not pass 'openshell policy lint', which said so above."
  assert_output --partial 'oshbx stops before it creates a sandbox'
  assert_not_called 'openshell sandbox create'
  assert_not_called '^docker build --'
  unset MOCK_POLICY_LINT_FAIL
  run oshbx "$d" rebuild
  assert_success
  awk '/^openshell policy lint/{if (b) exit 1; l = 1} /^docker build/{if (!l) exit 1; b = 1}
        /^openshell sandbox create/{if (!b) exit 1; c = 1} END{exit !c}' "$MOCK_LOG"
}

@test "sandbox-policy: The policy is part of the marker (A rule added): the sandbox is replaced at its next start, after its pull" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/network.yaml"
  ready proj a
  write_plugin mine </dev/null
  printf '  mine_api:\n    endpoints:\n      - host: example.com\n' >"$f"
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  echo twice >>"$(sb "$d")/a"
  printf '      - host: another.example\n' >>"$f"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced
  assert_file_contains "$d/a" twice
  assert_file_contains "$(assembled_policy)" 'another.example'
  assert_not_called '^docker build --'
}
