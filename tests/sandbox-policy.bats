#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

fragment() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1"
  printf '%s_api:\n  name: the rules of %s\n' "$1" "$1" >"$OSHBX_CFG/plugins/$1/network.yaml"
  [[ ! -f "$OSHBX_STATE_DIR/trust/$1" ]] || trust "$1"
}
linted_policy_is_created() {
  local p
  p="$(sed -n 's/^openshell policy lint //p' "$MOCK_LOG" | tail -n 1)"
  [[ -n "$p" ]]
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create .*--policy $p "
}

@test "sandbox-policy: The policy is assembled at each start (Plugins with rules): the assembled policy holds the base's static half, then the entries of aaa, mise, opencode and zz, in name order" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(cat -- "$base")" "$(cat "$(assembled_policy)")"
  linted_policy_is_created
  plugins_off a
  stub_harness aaa
  stub_harness opencode
  write_plugin pass </dev/null
  write_plugin mise </dev/null
  write_plugin zz </dev/null
  fragment aaa
  fragment opencode
  fragment mise
  fragment zz
  printf 'harness=opencode\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(
    cat -- "$base"
    printf 'network_policies:\n'
    sed 's/^./  &/' "$OSHBX_CFG/plugins/aaa/network.yaml" "$OSHBX_CFG/plugins/mise/network.yaml" \
      "$OSHBX_CFG/plugins/opencode/network.yaml" "$OSHBX_CFG/plugins/zz/network.yaml"
  )" "$(cat "$(assembled_policy)")"
  linted_policy_is_created
  run grep pass "$(assembled_policy)"
  assert_failure
}

@test "sandbox-policy: The policy is assembled at each start (Rules of the base's drop-ins): the *.yaml drop-ins of the base come after its static half and before those of every plugin" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  plugins_on mise
  mkdir -p -- "$OSHBX_CFG/bases/alpine.d"
  rule alpine_d_tools >"$OSHBX_CFG/bases/alpine.d/10-tools.yaml"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(
    cat -- "$base"
    printf 'network_policies:\n'
    sed 's/^./  &/' "$OSHBX_CFG/bases/alpine.d/10-tools.yaml" "$ROOT/plugins/mise/network.yaml"
  )" "$(cat "$(assembled_policy)")"
  linted_policy_is_created
}

@test "sandbox-policy: Form of a network fragment (A fragment of the mise plugin): each key of the mise plugin's network.yaml starts with mise_" {
  local f="$ROOT/plugins/mise/network.yaml" keys
  keys="$(grep -E '^[A-Za-z0-9_-]+:' "$f")"
  [[ -n "$keys" ]]
  run grep -v -E '^mise_[A-Za-z0-9_]+:$' <<<"$keys"
  assert_failure
  assert_output ''
}

@test "sandbox-policy: Form of a network fragment (An indented fragment): oshbx stops, gives the file and the line, and says to take the two spaces off" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/network.yaml"
  ready proj
  write_plugin mine </dev/null
  printf '  mine_api:\n    name: the rules of mine\n' >"$f"
  trust mine
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$f:1:"
  assert_output --partial 'Take the two leading spaces off each line'
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: Form of a network fragment (A line that is no key): oshbx stops and gives the file and the line" {
  local d="$BATS_TEST_TMPDIR/proj" dropin="$OSHBX_CFG/plugins/mise.d/10-paths.yaml"
  ready proj
  plugins_on mise
  write_drop_in mise 10-paths.yaml <<'YAML'
mine_paths:
  name: the paths
- path: /bin
YAML
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$dropin:3:"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: No middlewares in a fragment (A middleware declared): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/network.yaml"
  ready proj
  write_plugin mine </dev/null
  printf 'network_middlewares:\n  - name: mine\n' >"$f"
  trust mine
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$f declares network middlewares, which a fragment cannot do."
  assert_output --partial 'Take its network_middlewares line out'
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox create'
  assert_not_called 'openshell sandbox delete'
  printf 'mine_api:\n  # network_middlewares: no\n  network_middlewares: none\n' >"$f"
  trust mine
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
  printf 'tools_download:\n  name: the tools\n' >"$a"
  printf 'tools_download:\n  name: the same tools\n  endpoints:\n    - host: example.com\n' >"$z"
  trust aaa
  trust zzz
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the key tools_download is in two network fragments: $a and $z."
  assert_output --partial 'Rename it in one of them'
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox create'
  sed_i 's/^tools_download:/zzz_tools_download:/' "$z"
  trust zzz
  run oshbx "$d" rebuild
  assert_success
}

@test "sandbox-policy: The static half alone in the base (Rules in the base): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  printf 'network_policies:\n  mine:\n    name: rules in the base\n' >>"$base"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$base holds network_policies: the policy.yaml of a base is the static half only."
  assert_output --partial 'Move its rules into the network.yaml of a plugin'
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
  printf 'mount shared-tools /mnt/tools ro\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/tools\]\$"
  printf 'mount more-tools /mnt/later ro\n' | conf_plugin later
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/later, /mnt/tools\]\$"
  printf 'mount data /mnt/data\n' | conf_plugin last
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" "$ro, /mnt/later, /mnt/tools\]\$"
  assert_file_matches "$(assembled_policy)" '^  read_write: \[/tmp, /dev/null\]$'
}

@test "sandbox-policy: Read-only mounts join the policy (A list that cannot be extended): oshbx stops and names the file" {
  local d="$BATS_TEST_TMPDIR/proj" base="$OSHBX_CFG/bases/alpine/policy.yaml"
  ready proj
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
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
  printf 'mount shared-tools /mnt/tools ro\n' | conf_plugin mine
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "$base must write read_only as a list on one line: a volume is mounted read-only, and oshbx adds its target to that list"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: Linted before creation (The assembled policy is not valid): oshbx stops with what the lint printed, and no sandbox is created" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  # The mock fails every lint, so no fragment is on: the base alone fails.
  export MOCK_POLICY_LINT_FAIL='network_policies.mine_api.endpoints: unknown field "hosts"'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mock openshell: the policy is not valid: network_policies.mine_api.endpoints: unknown field "hosts"'
  assert_output --partial "the assembled policy does not pass 'openshell policy lint'"
  assert_not_called 'openshell sandbox create'
  assert_not_called '^docker build --'
  unset MOCK_POLICY_LINT_FAIL
  run oshbx "$d" rebuild
  assert_success
  awk '/^openshell policy lint/{if (b) exit 1; l = 1} /^docker build/{if (!l) exit 1; b = 1}
        /^openshell sandbox create/{if (!b) exit 1; c = 1} END{exit !c}' "$MOCK_LOG"
}

@test "sandbox-policy: Linted before creation (A fragment that fails alone): oshbx stops, names the drop-in and prints what the lint said" {
  local d="$BATS_TEST_TMPDIR/proj" dropin="$OSHBX_CFG/plugins/mine.d/10-api.yaml"
  ready proj
  write_plugin mine </dev/null
  write_drop_in mine 10-api.yaml <<'YAML'
mine_api:
  endpoints:
    - hosts: example.com
YAML
  export MOCK_POLICY_LINT_FAIL='network_policies.mine_api.endpoints: unknown field "hosts"'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mock openshell: the policy is not valid: network_policies.mine_api.endpoints: unknown field "hosts"'
  assert_output --partial "$dropin does not pass 'openshell policy lint'"
  run grep -c 'openshell policy lint' "$MOCK_LOG"
  assert_output 1
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: Linted before creation (A passing lint): oshbx doesn't print the output of the lint" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine </dev/null
  write_drop_in mine 10-api.yaml <<'YAML'
mine_api:
  endpoints:
    - hosts: example.com
YAML
  run oshbx "$d" rebuild
  assert_success
  refute_output --partial 'Policy is valid'
  refute_output --partial 'Gateway checks'
  run grep -c '^openshell policy lint' "$MOCK_LOG"
  assert_output 2
}

@test "sandbox-policy: The policy is part of the marker (A rule added): the sandbox is replaced at its next start, after its pull" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/network.yaml"
  ready proj a
  write_plugin mine </dev/null
  printf 'mine_api:\n  endpoints:\n    - host: example.com\n' >"$f"
  trust mine
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  echo twice >>"$(sb "$d")/a"
  printf '    - host: another.example\n' >>"$f"
  trust mine
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced
  assert_file_contains "$d/a" twice
  assert_file_contains "$(assembled_policy)" 'another.example'
  assert_not_called '^docker build --'
}

# A network fragment with one key, for the tests on the drop-ins of a plugin.
rule() {
  printf '%s:\n  name: the rules of %s\n  endpoints:\n    - host: example.com\n      port: 443\n' "$1" "$1"
}
fragment_of() { write_drop_in "$1" "$2"; }

@test "sandbox-policy: Network rules of a drop-in (An entry added): a *.yaml drop-in of mise adds its entry after the ones of its network.yaml" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_on mise
  rule mise_extra | fragment_of mise 10-extra.yaml
  run oshbx "$d" rebuild
  assert_success
  linted_policy_is_created
  awk '/^  mise_tools:/{a = NR} /^  mise_extra:/{b = NR} END{exit !(a && b && a < b)}' "$(assembled_policy)"
}

@test "sandbox-policy: Network rules of a drop-in (The rules reset): the line network alone in a conf drop-in leaves the rules of the *.yaml drop-ins alone" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_on mise
  rule mise_mine | fragment_of mise 20-mine.yaml
  printf 'network\n' | fragment_of mise 10-reset.conf
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$(assembled_policy)" '^  mise_mine:'
  run grep '^  mise_tools:' "$(assembled_policy)"
  assert_failure
}

@test "sandbox-policy: A drop-in adds and never replaces (An entry declared again): a drop-in that holds a key of the plugin's own network.yaml stops oshbx, which names the two files" {
  local d="$BATS_TEST_TMPDIR/proj" dropin="$OSHBX_CFG/plugins/mise.d/10-vale.yaml"
  ready proj
  plugins_on mise
  rule mise_tools | fragment_of mise 10-vale.yaml
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the key mise_tools is in two network fragments: $ROOT/plugins/mise/network.yaml and $dropin."
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: A drop-in adds and never replaces (A key of another plugin): a drop-in that holds the key of the fragment of another plugin stops oshbx, which names the two files" {
  local d="$BATS_TEST_TMPDIR/proj" dropin="$OSHBX_CFG/plugins/mise.d/10-tools.yaml"
  ready proj
  plugins_on mise
  write_plugin other </dev/null
  rule tools_download >"$OSHBX_CFG/plugins/other/network.yaml"
  trust other
  rule tools_download | fragment_of mise 10-tools.yaml
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the key tools_download is in two network fragments:"
  assert_output --partial "$OSHBX_CFG/plugins/other/network.yaml"
  assert_output --partial "$dropin"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-policy: A fragment that restricts an endpoint a profile allows (The tools of the gateway denied): oshbx assembles the drop-in that denies tools/call of mcp-add and refuses nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_on docker-mcp
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  # The entry as a user writes it in a drop-in: the endpoint as the profile names it, with a deny list.
  write_drop_in docker-mcp gateway-tools.yaml <<'YAML'
docker_mcp_gateway_tools:
  name: The tools the gateway adds to itself
  binaries:
    - path: /usr/local/bin/claude
    - path: /usr/local/bin/codex
    - path: /usr/local/bin/opencode
  endpoints:
    - host: host.openshell.internal
      port: 8811
      path: /mcp
      protocol: mcp
      enforcement: enforce
      mcp:
        allow_all_known_mcp_methods: true
        versions: ['2025-03-26', '2025-06-18', '2025-11-25', '2026-07-28']
      deny_rules:
        - method: tools/call
          tool: {any: [mcp-find, mcp-add, mcp-remove, code-mode, mcp-exec, mcp-config-set, mcp-create-profile, mcp-activate-profile, find-tools]}
YAML
  run oshbx "$d" rebuild
  assert_success
  run grep -c 'openshell policy lint' "$MOCK_LOG"
  assert_success
  assert_output 2
  run grep -c '^network_policies:' "$(assembled_policy)"
  assert_output 1
  assert_file_matches "$(assembled_policy)" '^  docker_mcp_gateway_tools:'
  assert_file_matches "$(assembled_policy)" 'deny_rules:'
  assert_file_matches "$(assembled_policy)" 'tools/call'
  assert_file_matches "$(assembled_policy)" 'mcp-add'
}
