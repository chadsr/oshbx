#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

credentialed() {
  local var vars="A_KEY"
  ((${#} == 0)) || vars="$*"
  configured proj
  {
    echo 'id: one'
    echo 'credentials:'
    echo '  - name: api_key'
    printf '    env_vars: [%s]\n' "${vars// /, }"
    echo '    required: true'
  } >"$XDG_CONFIG_HOME/openshell/profiles/one.yaml"
  sha256sum "$XDG_CONFIG_HOME"/openshell/profiles/*.yaml >"$OSHBX_STATE_DIR/profiles.sha256"
  export KEY="$BATS_TEST_TMPDIR/key"
  printf 'old\n' >"$KEY"
  write_plugin mine <<'PLUGIN'
mine_secret() { cat "$KEY"; }
PLUGIN
}
sandboxes() {
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"up","annotations":{"oshbx-repo":"/up"},"phase":"Ready"},
  {"name":"stopped","annotations":{"oshbx-repo":"/stopped"},"phase":"Stopped"},
  {"name":"theirs","annotations":{},"phase":"Ready"}]}'
}

@test "setup: The profiles (No profile): oshbx setup stops and names the directory" {
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_failure
  assert_output --partial "no profiles found in $XDG_CONFIG_HOME/openshell/profiles: copy a provider profile there"
  assert_not_called 'openshell profile'
}

# `run` disables -e. With it back on, a failed check stops with the example and the output in the message.
imports_example() {
  set -e
  local example="$1" id var
  echo "example: $example"
  run grep -E '^id: [a-z0-9-]+$' "$example"
  assert_success
  id="$(sed -n 's/^id://p' "$example" | tr -d ' ')"
  cp -- "$example" "$XDG_CONFIG_HOME/openshell/profiles/"
  run oshbx "$BATS_TEST_TMPDIR" setup
  echo "$output"
  assert_success
  assert_output --partial "==> profile import: ${id}"
  assert_output --partial "==> provider create: ${id}"
  var="$(sed -n 's/.*env_vars: *\[\(.*\)\].*/\1/p' "$example" | tr -d ' ')"
  [[ -n "$var" ]]
  assert_file_contains "$MOCK_LOG" "^  ${var}=from-pass$"
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The profiles (An example to copy): every example is a profile oshbx setup imports once a user copied it" {
  local example cfg="$XDG_CONFIG_HOME/openshell/profiles"
  write_plugin pass <<'PLUGIN'
pass_secret() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  for example in "$ROOT"/examples/profiles/*.yaml; do
    rm -rf -- "$cfg"
    mkdir -p -- "$cfg"
    rm -f -- "$OSHBX_STATE_DIR/profiles.sha256"
    forget_calls
    run imports_example "$example"
    assert_success
  done
}

@test "setup: The profiles (A quoted id): a profile with a quoted id and quoted credentials is imported as if they were not" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  cat >"$XDG_CONFIG_HOME/openshell/profiles/three.yaml" <<'YAML'
id: "three"
credentials:
  - name: api_key
    env_vars: ["A_KEY"]
    required: true
YAML
  write_plugin mine <<'PLUGIN'
mine_secret() { echo from-mine; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  assert_line '==> profile import: three'
  assert_line '==> provider create: three'
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-mine$'
  assert_file_exists "$OSHBX_TEST_SBOX/provider-three"
  refute_output --partial '"'
}

@test "setup: Import or update (Unknown to OpenShell): a profile that was added is imported" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  printf 'id: three\n' >"$XDG_CONFIG_HOME/openshell/profiles/three.yaml"
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  assert_line '==> profile import: one'
  assert_line '==> profile import: three'
  refute_output --partial 'profile update'
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
  assert_output --partial '==> provider create: three'
  refute_output --partial 'declare -x'
}

@test "setup: Import or update (Known to OpenShell): a profile OpenShell knows is updated with the resource version it stored" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  refute_output --partial 'profile import'
  assert_line '==> profile update: two'
  run calls '^openshell profile '
  assert_output "$(printf '%s\n' 'openshell profile lint -f' 'openshell profile describe one' 'openshell profile export one' \
    'openshell profile update -f' 'openshell profile lint -f' 'openshell profile describe two' 'openshell profile export two' \
    'openshell profile update -f')"
  assert_equal "$(printf 'id: two\nresource_version: 1\n')" "$(cat "$OSHBX_TEST_SBOX/profile-update-two.yaml")"
  assert_equal 'id: two' "$(cat "$XDG_CONFIG_HOME/openshell/profiles/two.yaml")"
}

@test "setup: The credential protocol (A plugin names the credential): the value comes from aaa, and pass is not asked" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  rm -rf -- "$OSHBX_CFG/plugins/mine"
  write_plugin aaa <<'PLUGIN'
aaa_secret() { echo from-aaa; }
PLUGIN
  write_plugin pass <<'PLUGIN'
pass_secret() { echo asked >"$BATS_TEST_TMPDIR/pass-asked"; echo from-pass; }
PLUGIN
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-aaa$'
  run grep from-pass "$MOCK_LOG"
  assert_failure
  assert_not_exists "$BATS_TEST_TMPDIR/pass-asked"
}

@test "setup: The credential protocol (No plugin gives it): the setup stops, and names the credential, the profile and that a plugin that does is needed" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  rm -rf -- "$OSHBX_CFG/plugins/mine"
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_failure
  assert_output --partial 'no plugin gives A_KEY for profile one: install a plugin that does, or write one'
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The credential protocol (A hook stops on it): the setup stops and names the plugin and the credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_secret() { echo "ERROR: unlock the store first" >&2; return 2; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'unlock the store first'
  assert_equal 1 "$(grep -c 'ERROR:' <<<"$output")"
  write_plugin mine <<'PLUGIN'
mine_secret() { return 3; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: the secret hook of plugin mine stopped with 3 on A_KEY'
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: A plugin that names a credential is asked first (The order): aaa is asked before zzz, and its answer wins" {
  local d="$BATS_TEST_TMPDIR/proj" asked="$BATS_TEST_TMPDIR/asked"
  credentialed A_KEY B_KEY
  rm -rf -- "$OSHBX_CFG/plugins/mine"
  export ASKED="$asked"
  write_plugin aaa <<'PLUGIN'
aaa_secret() {
  echo "aaa $1" >>"$ASKED"
  [[ "$1" == A_KEY ]] || return 1
  echo from-aaa
}
PLUGIN
  write_plugin zzz <<'PLUGIN'
zzz_secret() { echo "zzz $1" >>"$ASKED"; echo from-zzz; }
PLUGIN
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_equal "$(printf 'aaa A_KEY\naaa B_KEY\nzzz B_KEY')" "$(cat "$asked")"
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-aaa$'
  assert_file_contains "$MOCK_LOG" '^  B_KEY=from-zzz$'
}

@test "setup: No credential on a command line (A provider is created): no call to OpenShell carries the value in its arguments" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  printf 's3cret-value\n' >"$KEY"
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=s3cret-value$'
  refute_output --partial s3cret-value
  rm -- "$OSHBX_TEST_SBOX/provider-one"
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> provider create: one'
  assert_file_contains "$MOCK_LOG" '^  A_KEY=s3cret-value$'
  refute_output --partial s3cret-value
  run calls '^openshell '
  run grep -F s3cret-value <<<"$output"
  assert_failure
}

@test "setup: Providers follow their credential (A rotated key): oshbx setup updates the provider with the new value" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_file_contains "$MOCK_LOG" '^  A_KEY=old$'
  printf 'rotated\n' >"$KEY"
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> provider update: one'
  assert_file_contains "$MOCK_LOG" '^  A_KEY=rotated$'
  run grep '^  A_KEY=old$' "$MOCK_LOG"
  assert_failure
}

@test "setup: Running sandboxes apply the update (Only the running ones): no call asks a stopped sandbox to confirm the update" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  sandboxes
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> one: applied in up'
  assert_output --partial '==> two: applied in up'
  assert_not_called 'openshell sandbox provider status stopped'
  run grep -c '^openshell sandbox provider status up .* --wait$' "$MOCK_LOG"
  assert_output 2
}

@test "setup: Running sandboxes apply the update (One does not apply it): oshbx warns and the setup goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  sandboxes
  export MOCK_PROFILES=known MOCK_PROVIDER_STATUS_FAIL=up
  run oshbx "$d" setup
  assert_success
  assert_output --partial 'WARNING: running sandbox up did not apply the update of one'
  assert_output --partial 'WARNING: running sandbox up did not apply the update of two'
  assert_output --partial '==> setup done'
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: Running sandboxes apply the update (The update fails): the setup stops there" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  sandboxes
  write_plugin mine <<'PLUGIN'
mine_setup_post() { log "setup_post ran"; }
PLUGIN
  export MOCK_PROFILES=known MOCK_PROVIDER_UPDATE_FAIL=1
  run oshbx "$d" setup
  assert_failure
  assert_output --partial 'ERROR: provider update one failed'
  assert_not_called 'openshell provider update two'
  assert_not_called 'openshell sandbox provider status'
  refute_output --partial 'setup_post ran'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The stamp of the last setup (A profile was added): the session stops before the sandbox is replaced and says to run oshbx setup" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'id: three\n' >"$XDG_CONFIG_HOME/openshell/profiles/three.yaml"
  run oshbx "$d"
  assert_failure
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
  assert_not_called '^docker build --'
}

@test "setup: The stamp of the last setup (Nothing changed): the rebuild goes on to create the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'sandbox create'
  refute_output --partial 'oshbx setup'
}

@test "setup: A failed setup leaves no stamp (It fails halfway): no stamp exists, and the next session says to run oshbx setup" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine <<'PLUGIN'
mine_setup_post() { log "the plugin is not ready"; return 1; }
PLUGIN
  export MOCK_PROFILES=known
  export MOCK_PROVIDER_UPDATE_FAIL=1
  run oshbx "$d" setup
  assert_failure
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
  unset MOCK_PROVIDER_UPDATE_FAIL
  run oshbx "$d" setup
  assert_failure
  assert_output --partial '==> the plugin is not ready'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
  run oshbx "$d"
  assert_failure
  assert_output --partial "run 'oshbx setup'"
  assert_not_called 'openshell sandbox delete'
}

@test "setup: Sandboxes of other tools are left alone (A sandbox that is not ours): setup does not ask it to confirm an update, halt does not stop it, and prune does not delete it" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  sandboxes
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_output --partial '==> one: applied in up'
  refute_output --partial theirs
  assert_not_called 'openshell sandbox provider status theirs'
  mkdir -p -- "$OSHBX_STATE_DIR"
  run oshbx "$BATS_TEST_TMPDIR" halt
  assert_success
  assert_line '==> sandbox stop: up'
  refute_output --partial 'sandbox stop: theirs'
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  refute_output --partial theirs
  assert_not_called 'openshell sandbox delete'
}

@test "setup: The profiles (A block list): a profile whose env_vars is a block list, as openshell profile export writes it, is asked for its credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  cat >"$XDG_CONFIG_HOME/openshell/profiles/four.yaml" <<'YAML'
id: four
credentials:
  - name: api_key
    env_vars:
      - A_KEY
    required: true
YAML
  write_plugin mine <<'PLUGIN'
mine_secret() { echo from-mine; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  assert_line '==> profile import: four'
  assert_line '==> provider create: four'
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-mine$'
  assert_file_exists "$OSHBX_TEST_SBOX/provider-four"
}
