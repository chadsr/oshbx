#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

sandboxes() {
  export MOCK_SANDBOX_LIST='{"sandboxes":[
  {"name":"up","annotations":{"oshbx-repo":"/up"},"phase":"Ready"},
  {"name":"stopped","annotations":{"oshbx-repo":"/stopped"},"phase":"Stopped"},
  {"name":"theirs","annotations":{},"phase":"Ready"}]}'
}

@test "setup: The profiles (No profile): oshbx setup stops, names the directory and says to turn on a plugin that brings one" {
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_failure
  assert_output --partial "no profiles found in $XDG_CONFIG_HOME/openshell/profiles: run 'oshbx plugins enable anthropic', which brings one"
  assert_not_called 'openshell profile'
}

# A plugin anthropic with its profile, and a copy of the profile in the folder.
anthropic_twice() {
  local cfg="$XDG_CONFIG_HOME/openshell/profiles"
  mkdir -p -- "$OSHBX_CFG/plugins/anthropic" "$cfg"
  printf 'id: anthropic\nenv_vars: [ANTHROPIC_API_KEY]\n' >"$OSHBX_CFG/plugins/anthropic/profile.yaml"
  plugins_on anthropic
  cp -- "$OSHBX_CFG/plugins/anthropic/profile.yaml" "$cfg/anthropic.yaml"
}

@test "setup: One profile an id (A copy and the plugin): oshbx setup stops before it asks OpenShell anything, and names the id, both files and the way out" {
  local cfg="$XDG_CONFIG_HOME/openshell/profiles"
  anthropic_twice
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_equal 1 "$status"
  assert_output --partial "two profiles have the id anthropic: $cfg/anthropic.yaml and $OSHBX_CFG/plugins/anthropic/profile.yaml;"
  assert_output --partial "delete a file of the folder, or run 'oshbx plugins disable anthropic' for the one of a plugin"
  assert_not_called 'openshell'
}

@test "setup: One profile an id (Two files of the folder): with no plugin behind either file, the way out is to delete a file alone" {
  local cfg="$XDG_CONFIG_HOME/openshell/profiles"
  mkdir -p -- "$cfg"
  printf 'id: anthropic\n' >"$cfg/anthropic.yaml"
  cp -- "$cfg/anthropic.yaml" "$cfg/anthropic-copy.yaml"
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_equal 1 "$status"
  assert_line "ERROR: two profiles have the id anthropic: $cfg/anthropic-copy.yaml and $cfg/anthropic.yaml; delete a file of the folder"
  assert_not_called 'openshell'
}

@test "setup: One profile an id (One left): with the copy gone and the plugin on, oshbx setup imports the profile of the plugin" {
  local cfg="$XDG_CONFIG_HOME/openshell/profiles"
  anthropic_twice
  rm -- "$cfg/anthropic.yaml"
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  assert_output --partial '==> profile import: anthropic'
  assert_output --partial '==> provider create: anthropic'
  assert_file_contains "$MOCK_LOG" '^  ANTHROPIC_API_KEY=from-pass$'
}

# `run` disables -e. With it back on, a failed check stops with the plugin and the output in the message.
imports_profile() {
  set -e
  local name="$1" var
  echo "plugin: $name"
  use_bundled plugin "$name"
  run oshbx "$BATS_TEST_TMPDIR" setup
  echo "$output"
  assert_success
  assert_output --partial "==> profile import: ${name}"
  assert_output --partial "==> provider create: ${name}"
  var="$(sed -n 's/.*env_vars: *\[\(.*\)\].*/\1/p' "$OSHBX_CFG/plugins/$name/profile.yaml" | tr -d ' ')"
  [[ -n "$var" ]]
  assert_file_contains "$MOCK_LOG" "^  ${var}=from-pass$"
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The profiles (An example to copy): each bundled provider plugin brings a profile that oshbx setup imports once its plugin is on, with nothing in the folder" {
  local row name cfg="$XDG_CONFIG_HOME/openshell/profiles"
  export MOCK_PROFILES=import
  for row in "${PROVIDER_PLUGINS[@]}"; do
    name="${row%%|*}"
    rm -rf -- "$OSHBX_CFG/plugins" "$OSHBX_CFG/config" "$cfg"
    mkdir -p -- "$cfg"
    rm -f -- "$OSHBX_STATE_DIR/profiles.sha256"
    forget_calls
    write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
    run imports_profile "$name"
    assert_success
  done
}

@test "setup: The profiles (A profile of a plugin): oshbx setup treats the profile of a plugin as a file of the folder" {
  local name=anthropic as_file cfg="$XDG_CONFIG_HOME/openshell/profiles"
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  mkdir -p -- "$cfg"
  cp -- "$ROOT/plugins/$name/profile.yaml" "$cfg/$name.yaml"
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  as_file="$output"
  rm -f -- "$cfg/$name.yaml"
  rm -rf -- "$OSHBX_STATE_DIR" "$OSHBX_TEST_SBOX"
  mkdir -p -- "$OSHBX_STATE_DIR" "$OSHBX_TEST_SBOX"
  use_bundled plugin "$name"
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  assert_equal "$as_file" "$output"
}

@test "setup: The profiles (A profile replaced): the profile.yaml of the drop-in directory of a plugin that is on is linted and imported, and the plugin's own is not read" {
  local name=anthropic of_drop_in="$OSHBX_CFG/plugins/anthropic.d/profile.yaml"
  use_bundled plugin "$name"
  write_drop_in "$name" profile.yaml <<'YAML'
id: mine
env_vars: [MINE_KEY]
YAML
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  assert_output --partial '==> profile import: mine'
  assert_output --partial '==> provider create: mine'
  assert_file_contains "$MOCK_LOG" '^  MINE_KEY=from-pass$'
  # Not read: the profile names ANTHROPIC_API_KEY alone.
  run grep ANTHROPIC_API_KEY "$MOCK_LOG"
  assert_failure
  run cmp -- "$OSHBX_TEST_SBOX/profile-import-mine.yaml" "$of_drop_in"
  assert_success
}

@test "setup: The profiles (The plugin is off): oshbx setup asks OpenShell nothing about the profile of a plugin that is off" {
  local name=anthropic cfg="$XDG_CONFIG_HOME/openshell/profiles"
  oshbx "$BATS_TEST_TMPDIR" plugins enable "$name"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable "$name"
  assert_success
  forget_calls
  mkdir -p -- "$cfg"
  printf 'id: one\ncredentials:\n  - name: api_key\n    env_vars: [A_KEY]\n    required: true\n' >"$cfg/one.yaml"
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  assert_line '==> profile import: one'
  refute_output --partial "$name"
  run grep -c "$name" "$MOCK_LOG"
  assert_failure
}

@test "setup: The profiles (A plugin turned on after a setup): the session stops before oshbx replaces the sandbox and says to run 'oshbx setup'" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin anthropic
  run oshbx "$d"
  assert_equal 1 "$status"
  assert_output --partial "run 'oshbx setup': a profile changed or was added since the last setup: anthropic"
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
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
mine_credential() { echo from-mine; }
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
  assert_output "$(printf '%s\n' 'openshell profile lint -f' 'openshell profile describe one --global' 'openshell profile export one' \
    'openshell profile update -f' 'openshell profile lint -f' 'openshell profile describe two --global' 'openshell profile export two' \
    'openshell profile update -f')"
  assert_equal "$(printf 'id: two\nresource_version: 1\n')" "$(cat "$OSHBX_TEST_SBOX/profile-update-two.yaml")"
  assert_equal 'id: two' "$(cat "$XDG_CONFIG_HOME/openshell/profiles/two.yaml")"
}

@test "setup: The credential hook (The default plugin gives the credential): with credential=pass, the value comes from pass and keychain-macos is not asked" {
  local d="$BATS_TEST_TMPDIR/proj" asked="$BATS_TEST_TMPDIR/asked"
  credentialed
  plugins_off mine
  export ASKED="$asked"
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  write_plugin keychain-macos <<'PLUGIN'
keychain_macos_credential() { echo asked >"$ASKED"; echo from-keychain; }
PLUGIN
  printf 'credential=pass\n' >>"$OSHBX_CFG/config"
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-pass$'
  assert_not_exists "$asked"
}

@test "setup: The credential hook (No plugin gives it): the setup stops and gives the credential, the profile and the plugin, and says to set another default" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { return 1; }
PLUGIN
  run oshbx "$d" setup
  assert_failure
  assert_output --partial "ERROR: the plugin mine gives no A_KEY for profile one: store it where mine reads it, or turn on another credential plugin and make it the default: 'oshbx plugins enable keychain-macos', then 'oshbx plugins credential default keychain-macos'"
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: Credential plugins without a default (The Keychain and pass): the setup stops before it asks any plugin, names both, and says how to choose" {
  local d="$BATS_TEST_TMPDIR/proj" asked="$BATS_TEST_TMPDIR/asked"
  credentialed
  plugins_off mine
  export ASKED="$asked"
  write_plugin keychain-macos <<'PLUGIN'
keychain_macos_credential() { echo asked >"$ASKED"; echo from-keychain; }
PLUGIN
  write_plugin pass <<'PLUGIN'
pass_credential() { echo asked >"$ASKED"; echo from-pass; }
PLUGIN
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_failure
  assert_output --partial 'two credential plugins or more are on and config names none: keychain-macos and pass'
  assert_output --partial 'oshbx plugins credential default NAME'
  assert_output --partial 'oshbx plugins disable NAME'
  assert_not_exists "$asked"
  assert_not_called 'openshell provider'
}

@test "setup: The credential hook (A hook stops on it): the setup stops and names the plugin and the credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "ERROR: unlock the store first" >&2; return 2; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'unlock the store first'
  assert_output --partial "ERROR: the plugin mine can't read A_KEY for profile one: do what it printed above, then run 'oshbx setup' again"
  assert_equal 2 "$(grep -c 'ERROR:' <<<"$output")"
  write_plugin mine <<'PLUGIN'
mine_credential() { return 3; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: the credential hook of plugin mine stopped with 3 on A_KEY'
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The credential hook (A hook gives an empty value or more than one line): the setup stops and names the plugin and the credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { printf 'l1\nl2\n'; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial "ERROR: the credential hook of plugin mine gave more than one line for A_KEY: a credential is one line that isn't empty"
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
  write_plugin mine <<'PLUGIN'
mine_credential() { :; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial "ERROR: the credential hook of plugin mine gave an empty value for A_KEY: a credential is one line that isn't empty"
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The credential hook (A line of the conf gives it): where two plugins name the credential, the file of the first in load order gives the value, and no credential plugin is asked" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  mkdir -p -- "$HOME/.config/mine" "$HOME/.config/other"
  printf 'from-the-file\n' >"$HOME/.config/mine/key"
  printf 'from-the-other\n' >"$HOME/.config/other/key"
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "the hook ran" >>"$MOCK_LOG"; cat "$KEY"; }
PLUGIN
  printf 'credential A_KEY ~/.config/mine/key\n' >"$OSHBX_CFG/plugins/mine/plugin.conf"
  write_plugin other </dev/null
  printf 'credential A_KEY ~/.config/other/key\n' >"$OSHBX_CFG/plugins/other/plugin.conf"
  trust mine
  trust other
  export MOCK_PROFILES=known
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-the-file$'
  run grep 'the hook ran' "$MOCK_LOG"
  assert_failure
}

@test "setup: The credential hook (The file isn't there): for an optional credential the setup goes on as when the hook gives no value, and says that the credential is optional" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed false
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "the hook ran" >>"$MOCK_LOG"; return 1; }
PLUGIN
  printf 'credential A_KEY ~/.config/mine/key\n' >"$OSHBX_CFG/plugins/mine/plugin.conf"
  trust mine
  export MOCK_PROFILES=known
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_line '==> no A_KEY for profile one: the credential is optional'
  run grep 'the hook ran' "$MOCK_LOG"
  assert_failure
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: The credential hook (More than one line): the setup stops, names the credential and the path, and asks no credential plugin for it" {
  local d="$BATS_TEST_TMPDIR/proj" key="$HOME/.config/mine/key"
  credentialed
  mkdir -p -- "$HOME/.config/mine"
  printf 'one\ntwo\n' >"$key"
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "the hook ran" >>"$MOCK_LOG"; cat "$KEY"; }
PLUGIN
  printf 'credential A_KEY ~/.config/mine/key\n' >"$OSHBX_CFG/plugins/mine/plugin.conf"
  trust mine
  export MOCK_PROFILES=known
  forget_calls
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial "ERROR: the file of the credential A_KEY, $key, gives more than one line: a credential is one line that isn't empty"
  assert_not_called 'openshell provider'
  run grep 'the hook ran' "$MOCK_LOG"
  assert_failure
}

@test "setup: An optional credential (An optional credential without a value): the setup goes on, the provider gets a value that isn't empty, and the output says that the credential is optional" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed false
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { return 1; }
PLUGIN
  run oshbx "$d" setup
  assert_success
  assert_line '==> no A_KEY for profile one: the credential is optional'
  run grep -E '^  A_KEY=.+$' "$MOCK_LOG"
  assert_success
  assert_file_exists "$OSHBX_STATE_DIR/profiles.sha256"
}

@test "setup: An optional credential (An optional credential it can't read): the hook exits with 2, the setup stops and names the plugin, the credential and the profile, and the provider keeps its value" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed false
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "ERROR: the store is locked" >&2; return 2; }
PLUGIN
  forget_calls
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: the store is locked'
  assert_output --partial "ERROR: the plugin mine can't read A_KEY for profile one: do what it printed above, then run 'oshbx setup' again"
  refute_output --partial 'the credential is optional'
  assert_not_called 'openshell provider'
  assert_file_contains "$KEY" old
}

@test "setup: An optional credential (An optional credential with a value): the provider gets that value, as for any credential" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed false
  printf 'from-the-store\n' >"$KEY"
  export MOCK_PROFILES=known
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-the-store$'
  refute_output --partial 'the credential is optional'
}

@test "setup: The credential hook (A hook stops on it, after an optional credential): the setup stops on the credential that isn't optional" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  cat >"$XDG_CONFIG_HOME/openshell/profiles/one.yaml" <<'YAML'
id: one
credentials:
  - name: api_key
    required: false
    env_vars:
      - A_KEY
  - name: other
    env_vars: [B_KEY]
    required: true
YAML
  export MOCK_PROFILES=known
  write_plugin mine <<'PLUGIN'
mine_credential() { [[ "$1" != A_KEY ]] || return 1; return 3; }
PLUGIN
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_line '==> no A_KEY for profile one: the credential is optional'
  refute_output --partial 'B_KEY for profile one: the credential is optional'
  assert_not_called 'openshell provider'
  assert_not_exists "$OSHBX_STATE_DIR/profiles.sha256"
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

@test "setup: The stamp of the last setup (The same profiles): with the profiles as the last setup stored them, the rebuild goes on to create the sandbox" {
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
mine_credential() { echo from-mine; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  assert_line '==> profile import: four'
  assert_line '==> provider create: four'
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-mine$'
  assert_file_exists "$OSHBX_TEST_SBOX/provider-four"
}

@test "setup: The stamp of the last setup (A new profile): a profile that exists since the last setup stops the session before a replacement, and is named" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'id: mine\n' >"$XDG_CONFIG_HOME/openshell/profiles/mine.yaml"
  run oshbx "$d"
  assert_failure
  assert_output --partial "run 'oshbx setup': a profile changed or was added since the last setup: mine"
  assert_not_called 'openshell sandbox delete'
  assert_not_called 'openshell sandbox create'
}

@test "setup: The stamp of the last setup (A plugin turned off): a profile whose plugin was turned off after the last setup doesn't stop the session" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin docker-mcp
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker-mcp
  assert_success
  assert_output --partial 'removed the provider mcp-gateway and the credential it held, which isn'"'"'t printed'
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial 'sandbox create'
  refute_output --partial 'oshbx setup'
}

@test "setup: The stamp of the last setup (A plugin without a profile turned off): disable leaves profiles.sha256 as it was" {
  local d="$BATS_TEST_TMPDIR/proj" stamp="$OSHBX_STATE_DIR/profiles.sha256" before
  ready proj
  export MOCK_PROFILES=import
  oshbx "$d" setup >/dev/null 2>&1 || true
  plugins_on mise
  before="$(cat -- "$stamp")"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mise
  assert_success
  assert_equal "$before" "$(cat -- "$stamp")"
}

@test "setup: The credential hook (An entry it can't read): pass show fails, the setup stops with what pass printed, and the provider keeps its value" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  plugins_off mine
  use_bundled plugin pass
  mkdir -p -- "$HOME/.password-store/openshell"
  : >"$HOME/.password-store/openshell/A_KEY.gpg"
  export MOCK_PROFILES=known MOCK_PASS_RC=1
  forget_calls
  run oshbx "$d" setup
  assert_equal 1 "$status"
  assert_output --partial 'ERROR: pass cannot show openshell/A_KEY'
  assert_output --partial "ERROR: the plugin pass can't read A_KEY for profile one: do what it printed above, then run 'oshbx setup' again"
  assert_not_called 'openshell provider'
}
