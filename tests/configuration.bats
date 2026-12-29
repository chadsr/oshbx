#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

two_agents() {
  ready proj
  stub_harness claude claude
  stub_harness opencode opencode
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'echo claude >"$OSHBX_TEST_ROOT/ran"'
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'echo opencode >"$OSHBX_TEST_ROOT/ran"'
}
snapshot() {
  (
    cd -- "$1" && find oshbx | LC_ALL=C sort | while IFS= read -r p; do
      printf '%s %s %s %s\n' "$(file_kind "$p")" "$(file_mode "$p")" "$p" "$(readlink "$p" || true)"
    done
    find oshbx -type f -print0 | while IFS= read -r -d '' f; do sha256sum "$f"; done | LC_ALL=C sort -k2
  )
}
@test "configuration: One configuration folder (What is on): a harness and a plugin that config names are on, and nothing else is" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a docker
  rm -rf -- "$OSHBX_CFG/plugins/a"
  stub_harness opencode
  write_plugin mise <<'PLUGIN'
mise_push_post() { log "the mise plugin ran"; }
PLUGIN
  run oshbx "$d" diagnose
  assert_line 'ok    harness: opencode'
  assert_output --partial 'FAIL  driver: no compute driver plugin is on'
  # The directory of docker stays, and docker is off.
  run bash -c 'find "$1" -mindepth 1 -maxdepth 2 -type d | LC_ALL=C sort' _ "$OSHBX_CFG"
  assert_success
  assert_equal "$(printf '%s\n' "$OSHBX_CFG/bases" "$OSHBX_CFG/bases/alpine" "$OSHBX_CFG/plugins" "$OSHBX_CFG/plugins/docker" \
    "$OSHBX_CFG/plugins/mise" "$OSHBX_CFG/plugins/opencode")" "$output"
}

@test "configuration: oshbx never writes there (A setup and a session): oshbx writes nothing in the configuration folder" {
  local d="$BATS_TEST_TMPDIR/proj" before
  ready proj
  stub_harness a a
  harness_binary a 'true'
  export MOCK_PROFILES=1
  before="$(snapshot "$XDG_CONFIG_HOME")"
  run oshbx "$d" setup
  assert_success
  run oshbx "$d"
  assert_success
  assert_equal "$before" "$(snapshot "$XDG_CONFIG_HOME")"
}

@test "configuration: The plugins that are on (Name order): the hooks of the plugin a run before those of the plugin b, whatever the order of the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin b <<'PLUGIN'
b_push_post() { log "hook of b"; }
PLUGIN
  write_plugin a <<'PLUGIN'
a_push_post() { log "hook of a"; }
PLUGIN
  printf 'plugins=b a\n' >"$OSHBX_CFG/config"
  run oshbx "$d" push
  assert_success
  run grep -E '^==> hook of' <<<"$output"
  assert_success
  assert_line --index 0 '==> hook of a'
  assert_line --index 1 '==> hook of b'
}

@test "configuration: The plugins that are on (No line): with no plugins= line, no plugin is on, and the overview says off for each" {
  mkdir -p -- "$OSHBX_CFG/plugins/mine"
  : >"$OSHBX_CFG/plugins/mine/plugin.sh"
  assert_not_exists "$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  refute_output --partial ' on '
  assert_line --regexp '^plugin +off +- +mine +'
}

@test "configuration: The plugins that are on (A directory alone): a plugin that config doesn't name is off at the next run, though its directory stays" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the plugin ran"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial '==> the plugin ran'
  plugins_off mine
  run oshbx "$d" push
  assert_success
  refute_output --partial 'the plugin ran'
  assert_file_exists "$OSHBX_CFG/plugins/mine/plugin.sh"
}

@test "configuration: The configuration state is in config (Another machine): a copy of the configuration folder gives the same plugins on and the same default where oshbx is installed in another place, and asks once for the plugins of the folder" {
  local d="$BATS_TEST_TMPDIR/proj" home2="$BATS_TEST_TMPDIR/home2" root2="$BATS_TEST_TMPDIR/elsewhere/oshbx" here part
  ready proj
  stub_harness a a
  write_plugin mine <<'PLUGIN'
mine_diagnose() { echo "ok    mine, from $OSHBX_PLUGIN_DIR"; }
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default a
  assert_success
  here="$(oshbx "$BATS_TEST_TMPDIR" plugins)"
  # A copy of the folder, and oshbx installed in another place.
  mkdir -p -- "$root2" "$home2/.config" "$home2/.local/state"
  cp -R -- "$OSHBX_CFG" "$home2/.config/oshbx"
  cp -- "$OSHBX" "$root2/"
  for part in lib plugins bases; do ln -s "$ROOT/$part" "$root2/$part"; done
  local other="$home2/.config/oshbx"
  local -a there=(env HOME="$home2" XDG_CONFIG_HOME="$home2/.config" XDG_STATE_HOME="$home2/.local/state")
  run "${there[@]}" bash -c 'cd -- "$1" && bash "$2" plugins' _ "$BATS_TEST_TMPDIR" "$root2/oshbx"
  assert_success
  # The same plugins on and the same default; alone the trust differs, as nothing is trusted there yet.
  assert_equal "$(sed -E 's/ untrusted$/ trusted/' <<<"$output" | sed "s#$other#$OSHBX_CFG#g" | tr -s ' ')" \
    "$(tr -s ' ' <<<"$here")"
  run "${there[@]}" bash -c 'cd -- "$1" && bash "$2" diagnose' _ "$d" "$root2/oshbx"
  assert_failure
  assert_output --partial 'oshbx plugins enable a docker mine'
  run "${there[@]}" bash -c 'cd -- "$1" && bash "$2" plugins enable --yes a docker mine' _ "$BATS_TEST_TMPDIR" \
    "$root2/oshbx"
  assert_success
  run "${there[@]}" bash -c 'cd -- "$1" && bash "$2" diagnose' _ "$d" "$root2/oshbx"
  assert_output --partial 'ok    harness: a'
  assert_output --partial "ok    mine, from $other/plugins/mine"
}

@test "configuration: Checks on names and files (A name that is not allowed): oshbx stops, names the name and states the rule" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/My_Tool"
  printf 'plugins=My_Tool\n' >"$OSHBX_CFG/config"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'not a name for a plugin: My_Tool (a lowercase letter, then lowercase letters, digits and -)'
}

@test "configuration: Checks on names and files (No plugin file): a directory with none of the six files stops oshbx, which names them, and plugin.sh alone is a plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/one"
  printf '# notes\n' >"$OSHBX_CFG/plugins/one/README.md"
  plugins_on one
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin one in $OSHBX_CFG/plugins/one has none of plugin.conf, plugin.sh, sandbox.sh, image/,"
  assert_output --partial "network.yaml and profile.yaml"
  rm -- "$OSHBX_CFG/plugins/one/README.md"
  : >"$OSHBX_CFG/plugins/one/plugin.sh"
  trust one
  run oshbx "$d" pull
  assert_success
}

@test "configuration: A plugin on without a directory (A dangling link): a plugin that links to a path that does not exist stops oshbx, which names it and says where it points" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # mise is bundled too, and the link stops oshbx all the same.
  link_plugin mise "$BATS_TEST_TMPDIR/gone"
  plugins_on mise
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "plugins/mise is a link whose target is gone"
  assert_output --partial "$OSHBX_CFG/plugins/mise -> $BATS_TEST_TMPDIR/gone"
  assert_output --partial 'remove the link'
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_line --regexp -- "plugin +on +- +mise +$OSHBX_CFG/plugins/mise +data +untrusted$"
}

@test "configuration: A plugin on without a directory (A name with no plugin): a name in the line that is neither in the folder nor bundled stops oshbx, which says how to turn it off" {
  plugins_on nothere
  assert_file_contains "$OSHBX_CFG/config" '^plugins=nothere$'
  run oshbx "$BATS_TEST_TMPDIR" pull
  assert_failure
  assert_output --partial 'plugins/nothere is on in config'
  assert_output --partial "'oshbx plugins disable nothere'"
}

@test "configuration: A plugin on without a directory (A file in the way): a file where the directory of a plugin that is on should be stops oshbx, which names it" {
  mkdir -p -- "$OSHBX_CFG/plugins"
  : >"$OSHBX_CFG/plugins/docker"
  plugins_on docker
  run oshbx "$BATS_TEST_TMPDIR" pull
  assert_failure
  assert_output --partial "plugins/docker is not a directory: $OSHBX_CFG/plugins/docker"
}

@test "configuration: The enable command (Several names): config holds the three names, sorted, and the three are on" {
  assert_not_exists "$OSHBX_CFG"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable opencode docker pass
  assert_success
  assert_output $'==> enabled opencode\n==> enabled docker\n==> enabled pass'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker opencode pass$'
  assert_not_exists "$OSHBX_CFG/plugins"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +on +- +docker +bundled +code +trusted$'
  assert_line --regexp '^credential +on +auto +pass +bundled +code +trusted$'
  assert_line --regexp '^harness +on +auto +opencode +bundled +data +trusted$'
  assert_equal 3 "$(grep -c ' on ' <<<"$output")"
}

@test "configuration: The enable command (A plugin of the user's): enable writes the name of a directory of the folder, and the next run loads it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the plugin ran"; }
PLUGIN
  plugins_off mine
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine
  assert_success
  assert_output '==> enabled mine'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=mine$'
  run oshbx "$d" push
  assert_success
  assert_output --partial '==> the plugin ran'
}

@test "configuration: The enable command (A name that is not allowed): oshbx exits with status 1 and states the rule of a name" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable My_Tool
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'not a name for a plugin: My_Tool (a lowercase letter, then lowercase letters, digits and -)'
  run oshbx "$BATS_TEST_TMPDIR" plugins enable ''
  assert_failure
  assert_output --partial 'not a name for a plugin:  (a lowercase letter, then lowercase letters, digits and -)'
  assert_not_exists "$OSHBX_CFG"
}

@test "configuration: The names enable refuses (On already): a name that is on is reported and the line is left as it is, with status 0" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=docker # for work\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  assert_output '==> docker is on already'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker # for work$'
  # A directory of the user's turns on too.
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine
  assert_success
  assert_output '==> mine is on already'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker mine$'
}

@test "configuration: The names enable refuses (No such name): oshbx exits with status 1, names the name, points to oshbx plugins, and writes nothing" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable pass
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker nothere
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: no bundled plugin is called nothere (oshbx plugins lists them)"
  assert_file_contains "$OSHBX_CFG/config" '^plugins=pass$'
  assert_not_exists "$OSHBX_CFG/plugins"
}

@test "configuration: The names enable refuses (A link whose target is gone): oshbx exits with status 1 with one line that says it leaves the link and how to remove it, and the link is still there" {
  link_plugin mise "$BATS_TEST_TMPDIR/gone"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mise
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: plugins/mise is not a directory: oshbx leaves it (remove it with: rm -- $OSHBX_CFG/plugins/mise)"
  [[ -L "$OSHBX_CFG/plugins/mise" ]]
  assert_not_exists "$OSHBX_CFG/config"
}

@test "configuration: The names enable refuses (A file in the way): oshbx exits with status 1, names the file and leaves it, and the overview says off" {
  mkdir -p -- "$OSHBX_CFG/plugins"
  : >"$OSHBX_CFG/plugins/docker"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +off +- +docker +bundled +code +-$'
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: plugins/docker is not a directory: oshbx leaves it (remove it with: rm -- $OSHBX_CFG/plugins/docker)"
  assert_file_exists "$OSHBX_CFG/plugins/docker"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  assert_output '==> docker is off already'
  assert_file_exists "$OSHBX_CFG/plugins/docker"
}

@test "configuration: The disable command (A bundled plugin): config doesn't name docker afterwards, and docker is off at the next run" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  assert_output '==> disabled docker'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  run oshbx "$d" diagnose
  assert_output --partial 'FAIL  driver: no compute driver plugin is on'
}

@test "configuration: The disable command (A link): config doesn't name mine, mine is off at the next run, and the link is still there" {
  local d="$BATS_TEST_TMPDIR/proj" src="$BATS_TEST_TMPDIR/mine"
  project proj a
  mkdir -p -- "$src"
  printf 'mine_push_post() { log "the plugin ran"; }\n' >"$src/plugin.sh"
  link_plugin mine "$src"
  plugins_on mine
  run oshbx "$d" push
  assert_success
  assert_output --partial '==> the plugin ran'
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mine
  assert_success
  assert_output '==> disabled mine'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  [[ -L "$OSHBX_CFG/plugins/mine" ]]
  run oshbx "$d" push
  assert_success
  refute_output --partial 'the plugin ran'
}

@test "configuration: The disable command (A link whose target is gone): config doesn't name mise, and the link is still there" {
  link_plugin mise "$BATS_TEST_TMPDIR/gone"
  plugins_on mise
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mise
  assert_success
  assert_output --partial '==> disabled mise'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  [[ -L "$OSHBX_CFG/plugins/mise" ]]
}

@test "configuration: The disable command (A plugin of the user's): config doesn't name mine, and its directory is as it was" {
  local d="$BATS_TEST_TMPDIR/proj" before
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the plugin ran"; }
PLUGIN
  before="$(
    cat "$OSHBX_CFG/plugins/mine/plugin.sh"
    file_mode "$OSHBX_CFG/plugins/mine/plugin.sh"
  )"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mine
  assert_success
  assert_output '==> disabled mine'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_equal "$before" "$(
    cat "$OSHBX_CFG/plugins/mine/plugin.sh"
    file_mode "$OSHBX_CFG/plugins/mine/plugin.sh"
  )"
  run oshbx "$d" push
  assert_success
  refute_output --partial 'the plugin ran'
}

@test "configuration: What disable removes (The provider goes): config doesn't name anthropic, OpenShell no longer holds its provider nor its profile, and oshbx says so" {
  mkdir -p -- "$OSHBX_TEST_SBOX" "$XDG_CONFIG_HOME/openshell/profiles"
  touch "$OSHBX_TEST_SBOX/provider-anthropic"
  touch "$XDG_CONFIG_HOME/openshell/profiles/anthropic.yaml"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable anthropic
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable anthropic
  assert_success
  assert_line '==> disabled anthropic'
  assert_line '==> removed the provider anthropic and the credential it held, which isn'"'"'t printed'
  assert_line '==> removed the profile anthropic'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_not_exists "$OSHBX_TEST_SBOX/provider-anthropic"
  assert_not_exists "$XDG_CONFIG_HOME/openshell/profiles/anthropic.yaml"
  # The profile is the one of the platform, as the setup imported it.
  assert_file_contains "$MOCK_LOG" '^openshell profile describe anthropic --global$'
  assert_file_contains "$MOCK_LOG" '^openshell profile delete anthropic --global$'
}

@test "configuration: What disable removes (No provider to remove): with no provider in OpenShell, the profile goes and oshbx warns nothing" {
  mkdir -p -- "$XDG_CONFIG_HOME/openshell/profiles"
  touch "$XDG_CONFIG_HOME/openshell/profiles/anthropic.yaml"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable anthropic docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable anthropic docker
  assert_success
  assert_output '==> disabled anthropic
==> removed the profile anthropic
==> disabled docker'
  assert_not_exists "$XDG_CONFIG_HOME/openshell/profiles/anthropic.yaml"
}

@test "configuration: What disable removes (The gateway refuses): when OpenShell fails to delete the provider, oshbx warns with the command to run by hand" {
  mkdir -p -- "$OSHBX_TEST_SBOX"
  touch "$OSHBX_TEST_SBOX/provider-anthropic"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable anthropic
  assert_success
  MOCK_PROVIDER_DELETE_FAIL=1 run oshbx "$BATS_TEST_TMPDIR" plugins disable anthropic
  assert_success
  assert_line '==> disabled anthropic'
  assert_output --partial 'openshell provider delete anthropic'
  assert_output --partial 'openshell profile delete anthropic --global'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_file_exists "$OSHBX_TEST_SBOX/provider-anthropic"
}

@test "configuration: What disable removes (No profile): a plugin that brings no profile says nothing of a provider" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  assert_output '==> disabled docker'
}

@test "configuration: The names disable refuses (Off already): oshbx says so, exits with status 0, and leaves the line as it was" {
  run oshbx "$BATS_TEST_TMPDIR" plugins disable podman
  assert_success
  assert_output '==> podman is off already'
  assert_not_exists "$OSHBX_CFG"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable podman
  assert_success
  assert_output '==> podman is off already'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker$'
}

@test "configuration: The names disable refuses (A directory of the user's): a directory turns off like a bundled plugin, and it is as it was" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker mine
  assert_success
  assert_output $'==> disabled docker\n==> disabled mine'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_file_exists "$OSHBX_CFG/plugins/mine/plugin.sh"
}

@test "configuration: The names disable refuses (A name that is not allowed): oshbx exits with status 1, states the rule of a name, and config still names docker" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker My_Tool
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'not a name for a plugin: My_Tool (a lowercase letter, then lowercase letters, digits and -)'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker$'
}

@test "configuration: Bundled plugins are off until enabled (Nothing in the folder): the overview says off for every bundled one, and on for none" {
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --index 0 --regexp '^GROUP +ON +DEFAULT +NAME +FROM +TIER +TRUST$'
  assert_line --regexp '^harness +off +- +claude +bundled +data +-$'
  run grep ' on ' <<<"$output"
  assert_failure
}

@test "configuration: Bundled plugins are off until enabled (Enabled): config holds plugins=docker, and the next run loads the bundled plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off docker
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  assert_output '==> enabled docker'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=a docker$'
  assert_not_exists "$OSHBX_CFG/plugins/docker"
  run oshbx "$d" diagnose
  assert_success
  assert_output --partial 'ok    docker'
}

@test "configuration: oshbx never writes there (A plugin of the user's turned off): disable changes config alone, and leaves the directory of the plugin as it was" {
  local before
  write_plugin mine <<'PLUGIN'
PLUGIN
  before="$(snapshot "$XDG_CONFIG_HOME")"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mine
  assert_success
  assert_equal "$(grep -v -E 'oshbx/config ?$' <<<"$before")" "$(snapshot "$XDG_CONFIG_HOME" | grep -v -E 'oshbx/config ?$')"
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
}

@test "configuration: The overview (On and off): a bundled one and a directory of the user's that config names say on, and the others off and bundled" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +on +- +docker +bundled +code +trusted$'
  assert_line --regexp "^plugin +on +- +mine +$OSHBX_CFG/plugins/mine +code +trusted$"
  assert_line --regexp '^plugin +off +- +podman +bundled +code +-$'
  assert_equal 2 "$(grep -c ' on ' <<<"$output")"
}

@test "configuration: The overview (The order): the harnesses come first, then the credential plugins, then the others, each in name order, and a name has one line" {
  local kind names list
  # docker is on, from the bundled folder.
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  list="$output"
  run awk '$1 == "-" { other = 1 } $1 != "-" && other { exit 1 }
            $1 == "credential" { cred = 1 } $1 == "harness" && cred { exit 1 }' <<<"$list"
  assert_success
  for kind in harness credential -; do
    names="$(awk -v k="$kind" '$1 == k { print $4 }' <<<"$list")"
    assert_equal "$(sort <<<"$names")" "$names"
  done
  names="$(awk 'NR > 1 { print $4 }' <<<"$list")"
  assert_equal "$(sort -u <<<"$names")" "$(sort <<<"$names")"
}

@test "configuration: The overview (A harness the user wrote): its line says on and harness, and gives its path in the configuration folder" {
  stub_harness codex codex
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp "^harness +on +auto +codex +$OSHBX_CFG/plugins/codex +data +trusted$"
}

@test "configuration: The overview (One that replaces a bundled plugin): the plugin has one line, which says on and gives the path of its directory" {
  use_bundled plugin mise
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp "^plugin +on +- +mise +$OSHBX_CFG/plugins/mise +"
  assert_equal 1 "$(grep -c ' mise ' <<<"$output")"
}

@test "configuration: A group's listing (The harnesses): oshbx plugins harness prints a line for claude and one for opencode, and none for docker" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins harness
  assert_success
  assert_line --index 0 --regexp '^GROUP +ON +DEFAULT +NAME +FROM +TIER +TRUST$'
  assert_line --regexp '^harness +off +- +claude +bundled +data +-$'
  assert_line --regexp '^harness +off +- +opencode +bundled +data +-$'
  refute_output --partial docker
  run oshbx "$BATS_TEST_TMPDIR" plugins credential
  assert_success
  assert_line --regexp '^credential +off +- +pass +bundled +code +-$'
  refute_output --partial docker
}

@test "configuration: The default command (Set): oshbx plugins harness default opencode says what it set, and config holds the line" {
  stub_harness opencode
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  assert_success
  assert_output '==> the default harness is opencode'
  assert_file_contains "$OSHBX_CFG/config" '^harness=opencode$'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=opencode$'
}

@test "configuration: The default command (Replaced): config holds one harness= line afterwards, and its other lines stay" {
  stub_harness claude claude
  stub_harness opencode opencode
  printf 'base=alpine\nharness=claude\n' >>"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  assert_success
  assert_file_contains "$OSHBX_CFG/config" '^base=alpine$'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=claude opencode$'
  run grep -c '^harness=' "$OSHBX_CFG/config"
  assert_success
  assert_output 1
  assert_file_contains "$OSHBX_CFG/config" '^harness=opencode$'
}

@test "configuration: The default command (Off): a plugin that is off stops the command, with the line that turns it on" {
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default codex
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: codex is off: run 'oshbx plugins enable codex' first"
  assert_not_exists "$OSHBX_CFG/config"
}

@test "configuration: The default command (Another group): a plugin of another group stops the command, which names the harnesses that are on" {
  stub_harness claude claude
  stub_harness opencode opencode
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default docker
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'docker is not a harness: the harnesses on are claude and opencode'
  plugins_off opencode
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default docker
  assert_output --partial 'docker is not a harness: the harnesses on are claude. Run'
  run grep '^harness=' "$OSHBX_CFG/config"
  assert_failure
}

@test "configuration: The default in the overview (The default column): set for the one config names, auto for the only one of a group that is on, and - for the rest" {
  stub_harness claude claude
  stub_harness opencode opencode
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker pass
  assert_success
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^harness +on +set +claude +'
  assert_line --regexp '^harness +on +- +opencode +'
  assert_line --regexp '^credential +on +auto +pass +bundled +code +trusted$'
  assert_line --regexp '^plugin +on +- +docker +bundled +code +trusted$'
  # A default whose plugin is off still says set.
  plugins_off claude
  rm -rf -- "$OSHBX_CFG/plugins/claude"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^harness +off +set +claude +bundled +data +-$'
}

@test "configuration: oshbx never writes there (A default set): the command writes the line of config alone, and the rest of the folder is as it was" {
  local before after
  stub_harness opencode
  before="$(snapshot "$XDG_CONFIG_HOME")"
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  assert_success
  after="$(snapshot "$XDG_CONFIG_HOME")"
  assert_equal "$(grep -v -E 'oshbx/config ?$' <<<"$before")" "$(grep -v -E 'oshbx/config ?$' <<<"$after")"
  assert_file_contains "$OSHBX_CFG/config" '^harness=opencode$'
}

@test "configuration: oshbx never writes there (Enable and disable): the two commands write config alone, which keeps an empty plugins= line" {
  local before after
  before="$(snapshot "$XDG_CONFIG_HOME" 2>/dev/null)"
  assert_equal '' "$before"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  after="$(snapshot "$XDG_CONFIG_HOME")"
  # The folder itself remains, with config alone in it.
  assert_equal '' "$(grep -v -E 'oshbx/config ?$|^directory [0-7]+ oshbx ?$' <<<"$after")"
  assert_equal 3 "$(grep -c . <<<"$after")"
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_not_exists "$OSHBX_CFG/plugins"
}

@test "configuration: plugins runs before the plugins load (A default set with a broken plugin): a harness whose plugin.sh fails to load can be set as the default" {
  mkdir -p -- "$BATS_TEST_TMPDIR/broken"
  printf 'harness opencode\n' >"$BATS_TEST_TMPDIR/broken/plugin.conf"
  printf 'if then\n' >"$BATS_TEST_TMPDIR/broken/plugin.sh"
  link_plugin opencode "$BATS_TEST_TMPDIR/broken"
  plugins_on opencode
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  assert_success
  assert_output '==> the default harness is opencode'
  assert_file_contains "$OSHBX_CFG/config" '^harness=opencode$'
}

@test "configuration: plugins runs before the plugins load (A plugin that fails to load): disable drops a plugin whose plugin.sh fails to load from the line" {
  mkdir -p -- "$BATS_TEST_TMPDIR/broken"
  printf 'if then\n' >"$BATS_TEST_TMPDIR/broken/plugin.sh"
  link_plugin broken "$BATS_TEST_TMPDIR/broken"
  plugins_on broken
  run oshbx "$BATS_TEST_TMPDIR" pull
  assert_failure
  assert_output --partial 'syntax error'
  run oshbx "$BATS_TEST_TMPDIR" plugins disable broken
  assert_success
  assert_output '==> disabled broken'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  [[ -L "$OSHBX_CFG/plugins/broken" ]]
}

@test "configuration: plugins runs before the plugins load (A setting that stops oshbx): a config with an unknown setting doesn't stop the overview" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'aget=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --index 0 --regexp '^GROUP +ON +DEFAULT +NAME +FROM +TIER +TRUST$'
}

@test "configuration: plugins runs before the plugins load (A tree without the bundled folders): the overview is the header alone, and enable refuses a name" {
  local src="$BATS_TEST_TMPDIR/src"
  mkdir -p -- "$src/lib"
  cp -- "$ROOT/oshbx" "$src/"
  cp -R -- "$ROOT/lib/oshbx" "$src/lib/"
  run bash -c 'cd -- "$1" && bash "$2" plugins' _ "$BATS_TEST_TMPDIR" "$src/oshbx"
  assert_success
  assert_output --regexp '^GROUP +ON +DEFAULT +NAME +FROM +TIER +TRUST$'
  run bash -c 'cd -- "$1" && bash "$2" plugins enable docker' _ "$BATS_TEST_TMPDIR" "$src/oshbx"
  assert_failure
  assert_output "ERROR: no bundled plugin is called docker (oshbx plugins lists them)"
}

@test "configuration: The settings of config (A default harness): a session without a harness word runs the harness config names" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: The settings of config (A default credential plugin): credential= is a setting oshbx knows, and the overview says pass is the default" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  run oshbx "$BATS_TEST_TMPDIR" plugins enable pass
  assert_success
  printf 'credential=pass\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" pull
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins credential
  assert_success
  assert_line --regexp '^credential +on +set +pass +bundled +code +trusted$'
}

@test "configuration: An unknown setting stops oshbx (A misspelt setting): oshbx stops and names aget in config" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG"
  printf 'aget=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "unknown setting aget in $OSHBX_CFG/config"
  assert_output --partial 'the settings are harness=, credential=, plugins=, base=, from= and template='
}

@test "configuration: The default of a group (Named and on): oshbx runs the harness config names, of two that are on" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'harness=opencode\n' >>"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal opencode "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: A default that is off, or of another group (Named and not on): oshbx stops and says that the claude harness is not on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_failure
  assert_output --partial 'the claude harness that config names is not on'
  assert_output --partial "run 'oshbx plugins enable claude'"
  assert_output --partial "oshbx plugins harness default NAME"
}

@test "configuration: A default that is off, or of another group (Named and no harness): oshbx stops, says that docker is no harness, and names the harnesses that are on" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  plugins_off a
  printf 'harness=docker\n' >>"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_failure
  assert_output --partial 'docker is not a harness: the harnesses on are claude and opencode'
}

@test "configuration: The default of a group (One of the group on): oshbx runs the only harness that is on" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  plugins_off a opencode
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: The default of a group (Two of the group and no default): oshbx stops and prints oshbx claude and oshbx opencode" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  plugins_off a
  run oshbx "$d"
  assert_failure
  assert_line '  oshbx claude'
  assert_line '  oshbx opencode'
  assert_output --partial 'oshbx plugins harness default NAME'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'two harnesses or more are on and config names none'
  assert_not_called '^docker build'
}

@test "configuration: A session lists the harnesses (Harnesses without a default): oshbx prints oshbx claude, oshbx opencode and the command that sets a default" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  plugins_off a
  run oshbx "$d"
  assert_failure
  assert_line --regexp '^ +oshbx claude$'
  assert_line --regexp '^ +oshbx opencode$'
  assert_output --partial 'oshbx plugins harness default NAME'
}

@test "configuration: The default of a group (None on): oshbx stops and says to run oshbx plugins enable" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  git -C "$d" commit -q --allow-empty -m init
  use_bundled base alpine
  run oshbx "$d"
  assert_failure
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable claude' (the harnesses there are: claude, codex and opencode)"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable claude' (the harnesses there are: claude, codex and opencode)"
  assert_not_called '^docker build'
}

@test "configuration: Commands without a harness (A stop with no harness): the stop runs, and so do push, pull, discard and prune" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  for CMD in stop push pull discard; do
    run oshbx "$d" "$CMD"
    assert_success
  done
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d").stopped"
  listed proj "$d"
  run oshbx "$d" prune
  assert_success
  assert_output --partial "==> pruned: $(sb_name "$d")"
}

@test "configuration: Locations resolve through the XDG variables (Variables set away from the defaults): oshbx reads its configuration and writes its state only there" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$BATS_TEST_TMPDIR/elsewhere/config" st="$BATS_TEST_TMPDIR/elsewhere/state"
  rm -rf -- "$HOME/.config" "$HOME/.local"
  # shellcheck disable=SC2030  # a later test reads the variable as setup() sets it
  export XDG_CONFIG_HOME="$cfg" XDG_STATE_HOME="$st"
  OSHBX_STATE_DIR="$st/oshbx-sync"
  project proj a
  assert_file_exists "$st/oshbx-sync/$(sb_name "$d").env"
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  assert_not_exists "$HOME/.config"
  assert_not_exists "$HOME/.local"
  run bash -c 'cd -- "$1" && bash "$2" setup' _ "$d" "$OSHBX"
  assert_failure
  assert_output --partial "no profiles found in $cfg/openshell/profiles"
}

@test "configuration: Locations resolve through the XDG variables (Variables unset): oshbx uses \$HOME/.config and \$HOME/.local/state" {
  local d="$BATS_TEST_TMPDIR/proj"
  unset XDG_CONFIG_HOME XDG_STATE_HOME
  project proj a
  assert_file_exists "$HOME/.local/state/oshbx-sync/$(sb_name "$d").env"
  mkdir -p -- "$HOME/.config/oshbx/plugins/mine"
  echo 'mine_push_post() { log "loaded from home"; }' >"$HOME/.config/oshbx/plugins/mine/plugin.sh"
  plugins_on mine
  run oshbx "$d" push
  assert_success
  assert_output --partial '==> loaded from home'
  run bash -c 'cd -- "$1" && bash "$2" setup' _ "$d" "$OSHBX"
  assert_failure
  assert_output --partial "no profiles found in $HOME/.config/openshell/profiles"
}

@test "configuration: Two fixed host paths (A scratch folder elsewhere): with TMPDIR set, oshbx keeps its scratch files under \$TMPDIR/oshbx" {
  local d="$BATS_TEST_TMPDIR/proj" other="$BATS_TEST_TMPDIR/elsewhere"
  project proj a
  mkdir -p -- "$other"
  export TMPDIR="$other"
  run oshbx "$d" pull
  assert_success
  [[ -d "$other/oshbx" ]]
  assert_equal 700 "$(file_mode "$other/oshbx")"
  assert_equal '' "$(ls -A -- "$other/oshbx")"
}

@test "configuration: Globals for plugins (A plugin finds the state folder): a hook reads the resolved oshbx-sync folder, wherever the XDG variables point" {
  local d="$BATS_TEST_TMPDIR/proj" st="$BATS_TEST_TMPDIR/elsewhere/state"
  export XDG_STATE_HOME="$st"
  # shellcheck disable=SC2030,SC2031,SC2034  # oshbx, started later in the test, reads it as a global
  OSHBX_STATE_DIR="$st/oshbx-sync"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "state is $STATE_DIR; config is $OSHBX_CFG; openshell is $OPENSHELL_CFG"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  # shellcheck disable=SC2031  # setup() sets it for this test, not the earlier test that overrides it
  assert_output --partial "==> state is $st/oshbx-sync; config is $XDG_CONFIG_HOME/oshbx;"
  # shellcheck disable=SC2031  # setup() sets it for this test, not the earlier test that overrides it
  assert_output --partial "openshell is $XDG_CONFIG_HOME/openshell"
}

@test "configuration: The settings of config (A comment after the value): the comment and the blanks are not part of the value" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'harness=claude # the harness to run\nbase=alpine   \n' >>"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: The lines of config (Blanks after the value): a value followed by blanks is the value alone" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'base=alpine   \n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build --no-cache '
}

@test "configuration: The lines of config (No file): with no config file, no plugin is on and no group has a default" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  git -C "$d" commit -q --allow-empty -m init
  use_bundled base alpine
  assert_not_exists "$OSHBX_CFG/config"
  run oshbx "$d"
  assert_failure
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable claude' (the harnesses there are: claude, codex and opencode)"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  refute_output --partial ' on '
  refute_output --partial ' set '
}

@test "configuration: The settings of config (The plugins that are on): the claude harness and the docker plugin are on, and the rest are off" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'plugins=claude docker\n' >"$OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_output --partial 'ok    harness: claude'
  assert_output --partial 'ok    docker'
}

@test "configuration: The settings of config (A comment after the names): the comment is not part of the names" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'plugins=claude docker # for work\n' >"$OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_output --partial 'ok    harness: claude'
  assert_output --partial 'ok    docker'
}

@test "configuration: \$(from=) or \$(template=), not both (Both): oshbx stops, names config and says that the two can't be set together" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  printf 'from=ghcr.io/example/sandbox:latest\ntemplate=my-tmpl\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "from= and template= cannot both be set in $OSHBX_CFG/config"
  assert_not_called 'openshell sandbox create'
}

@test "configuration: Bundled base fallback: alpine resolves from bundled bases, and a user base overrides it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/bases"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build --no-cache '
  mkdir -p -- "$OSHBX_CFG/bases"
  ln -s "$BATS_TEST_TMPDIR/gone" "$OSHBX_CFG/bases/alpine"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'bases/alpine is a link whose target is gone'
  rm -- "$OSHBX_CFG/bases/alpine"
  cp -R -- "$ROOT/bases/alpine" "$OSHBX_CFG/bases/alpine"
  : >"$OSHBX_CFG/bases/alpine/user-alpine-marker"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: user-alpine-marker$'
}

@test "configuration: Driverless mode: from= and template= work without a driver plugin or docker" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  plugins_off docker
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  printf 'harness a\npersist /sandbox/.local/share/a\n' >"$OSHBX_CFG/plugins/a/plugin.conf"
  trust a
  harness_binary a 'true'
  # Hide docker from PATH to prove that the core runs without a docker binary.
  eval 'command() { [[ "$1 $2" != "-v docker" ]] || return 1; builtin command "$@"; }'
  export -f command

  # Without a driver plugin, and without from= or template=, rebuild and diagnose fail.
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable docker', or set from= or template= in $OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_failure
  assert_line "FAIL  driver: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable docker', or set from= or template= in $OSHBX_CFG/config"

  # Image layers when the builder driver is absent.
  mkdir -p -- "$OSHBX_CFG/plugins/layered/image"
  plugins_on layered
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/layered/image/Dockerfile"
  trust layered
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: image layers require a driver plugin that builds images: run 'oshbx plugins enable docker', or set from= or template= in $OSHBX_CFG/config"
  plugins_off layered
  rm -rf -- "$OSHBX_CFG/plugins/layered"

  # With from= set, a mount line still fails without a volume driver.
  printf 'from=ghcr.io/example/sandbox:latest\nplugins=a\n' >"$OSHBX_CFG/config"
  write_conf mnt <<'CONF'
mount shared-vol /mnt/shared ro
CONF
  plugins_on mnt
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: the mount lines of mnt require a driver plugin that supports volumes: run 'oshbx plugins enable docker', or 'oshbx plugins disable mnt' to turn a plugin that mounts off"
  plugins_off mnt

  # With from= alone, diagnose and a session succeed. They never call docker.
  forget_calls
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    sandbox source: from ghcr.io/example/sandbox:latest'
  assert_not_called '^docker '
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create --detach --from ghcr.io/example/sandbox:latest "
  assert_not_called 'openshell sandbox create .*--driver-config-json'
  assert_not_called '^docker '

  printf 'template=my-tmpl\nplugins=a\n' >"$OSHBX_CFG/config"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create --detach --template my-tmpl "
  assert_not_called '^docker '
}

@test "configuration: Driverless mode: template= with plugins/docker is refused before anything is deleted" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  printf 'template=my-tmpl\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_failure
  assert_line "FAIL  template: template= cannot be used with plugins/docker (run 'oshbx plugins disable docker' to use a template)"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: template= cannot be used with plugins/docker (run 'oshbx plugins disable docker' to use an OpenShell template)"
  assert_not_called 'openshell sandbox delete'
}

@test "configuration: The paths a repository's pushes send (Several paths): oshbx.with held twice sends both paths on every push" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '.env\nsecrets/\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  mkdir -p -- "$d/secrets"
  printf 'x\n' >"$d/secrets/x"
  git -C "$d" config --local --add oshbx.with .env
  git -C "$d" config --local --add oshbx.with secrets
  run oshbx "$d" push
  assert_success
  assert_file_contains "$(sb "$d")/.env" KEY=1
  assert_file_exists "$(sb "$d")/secrets/x"
}

@test "configuration: The paths a repository's pushes send (Local alone): an oshbx.with of the global git configuration alone sends nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  printf '[oshbx]\n\twith = .env\n' >"$GIT_CONFIG_GLOBAL"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$(sb "$d")/.env"
  # git treats the setting as on. oshbx alone reads the local configuration.
  run git -C "$d" config --get-all oshbx.with
  assert_output .env
}

@test "configuration: The paths a repository's pushes send (Relative to the top level): a push that runs from pkg sends .env of the top level, and not the one next to it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$d/pkg"
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=top\n' >"$d/.env"
  printf 'KEY=pkg\n' >"$d/pkg/.env"
  git -C "$d" config --local --add oshbx.with .env
  run oshbx "$d/pkg" push
  assert_success
  assert_file_contains "$(sb "$d")/.env" 'KEY=top'
  assert_not_exists "$(sb "$d")/pkg/.env"
}

@test "configuration: The paths a repository's pushes send (The repository itself): an oshbx.with of . stops the push and gives the command that takes it out" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git -C "$d" config --local --add oshbx.with .
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'every ignored path would go in'
  assert_output --partial 'git config --local --unset oshbx.with .'
  assert_not_called 'openshell sandbox upload'
}

@test "configuration: The paths a repository's pushes send (A pattern): a file that git ignores and that appears under the pattern later goes in with the next push" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'secrets/\n' >"$d/.gitignore"
  git -C "$d" config --local --add oshbx.with 'secrets/*.pem'
  mkdir -p -- "$d/secrets"
  printf 'one\n' >"$d/secrets/one.pem"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$(sb "$d")/secrets/one.pem" one
  printf 'two\n' >"$d/secrets/two.pem"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$(sb "$d")/secrets/two.pem" two
}

@test "configuration: The paths a repository's pushes send (oshbx leaves the configuration alone): a session that reads oshbx.with leaves .git/config as it was" {
  local d="$BATS_TEST_TMPDIR/proj" before="$BATS_TEST_TMPDIR/config.before"
  ready proj a
  stub_harness a a
  harness_binary a 'true'
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  git -C "$d" config --local --add oshbx.with .env
  cp -- "$d/.git/config" "$before"
  run oshbx "$d"
  assert_success
  assert_file_contains "$(sb "$d")/.env" KEY=1
  run cmp "$before" "$d/.git/config"
  assert_success
}

@test "configuration: A name that is a word of the command (A word of the command): plugins enable default refuses the plugin named default with one line, and writes nothing" {
  mkdir -p -- "$OSHBX_CFG/plugins/default"
  printf 'harness notes\n' >"$OSHBX_CFG/plugins/default/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable default
  assert_failure
  assert_equal 1 "$status"
  assert_equal 1 "${#lines[@]}"
  assert_output --partial "a plugin can't be named like a word of oshbx plugins: default"
  run grep 'default' "$OSHBX_CFG/config"
  assert_failure
}

@test "configuration: The order of the lines of the overview (On first): those on come first, in the order of their groups and names, and the columns line up" {
  use_bundled plugin opencode
  use_bundled plugin pass
  use_bundled plugin mise
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_equal $'on opencode\non pass\non mise\noff claude\noff docker' \
    "$(awk '$4 ~ /^(opencode|pass|mise|claude|docker)$/ {print $2, $4}' <<<"$output")"
  local n
  n="$(awk '/^GROUP/{print index($0, "NAME")}' <<<"$(oshbx "$BATS_TEST_TMPDIR" plugins)")"
  # The name of every line starts where the header's NAME does, whatever came before it.
  oshbx "$BATS_TEST_TMPDIR" plugins | awk -v n="$n" 'NF && $1 != "GROUP" {
    if (substr($0, n - 1, 1) != " " || substr($0, n, 1) ~ /[ -]/) exit 1
  }'
  assert_success
}

@test "configuration: The order of the lines of the overview (The default first): the harness config names comes before the others that are on" {
  use_bundled plugin claude
  use_bundled plugin opencode
  use_bundled plugin codex
  printf 'harness=opencode\n' >>"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins harness
  assert_success
  assert_equal $'opencode\nclaude\ncodex' "$(awk '$2 == "on" {print $4}' <<<"$output")"
  assert_line --regexp '^harness +on +set +opencode '
}

@test "configuration: The tier and the trust of a line (Three plugins): code or data, then trusted, changed, untrusted or a dash" {
  project proj a
  plugins_on docker
  printf 'description Other\n' | conf_plugin other
  printf 'description Mine\n' | conf_plugin mine
  # shellcheck disable=SC2031  # the subshell above set it for this oshbx
  rm -f -- "$OSHBX_STATE_DIR/trust/other"
  printf 'persist /sandbox/.local/share/mine\n' >>"$OSHBX_CFG/plugins/mine/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +on +- +docker +bundled +code +trusted$'
  assert_line --regexp '^plugin +on +- +mine +[^ ]+ +data +changed$'
  assert_line --regexp '^plugin +on +- +other +[^ ]+ +data +untrusted$'
  assert_line --regexp '^plugin +off +- +podman +bundled +code +-$'
  assert_line --regexp '^GROUP +ON +DEFAULT +NAME +FROM +TIER +TRUST$'
}

@test "configuration: The group before the state in default (Another group, and off): oshbx says first that docker is no harness, and names the harnesses that are on" {
  use_bundled plugin claude
  run oshbx "$BATS_TEST_TMPDIR" plugins harness default docker
  assert_failure
  assert_output --partial 'docker is not a harness: the harnesses on are claude'
}

@test "configuration: A drop-in directory in the overview (With drop-ins): the line of a plugin with two drop-ins says so" {
  plugins_on mise
  printf 'instruct Ask first.\n' | write_drop_in mise 10-a.conf
  printf '  mise_mine:\n    name: a rule of mine\n' | write_drop_in mise 20-b.yaml
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +on +- +mise +bundled \+ 2 drop-ins '
}

@test "configuration: A drop-in directory in the overview (A directory that is no plugin): a directory with none of the six files gets no line" {
  mkdir -p -- "$OSHBX_CFG/plugins/notes"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  run grep -E ' notes( |$)' <<<"$output"
  assert_failure
}

@test "configuration: A drop-in directory in the overview (A word that is no name): a word of the plugins= line that is no name gets no line, and the overview says it left it out" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=opencode,pass\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^harness +off +- +opencode +bundled +data +-$'
  run grep -F 'opencode,pass' <<<"$output"
  assert_success
  assert_output 'left out of plugins=, as it is no name: opencode,pass'
}

@test "configuration: A drop-in directory in the overview (A directory that names no plugin): the overview warns about docker-mc.d and gives it no line" {
  mkdir -p -- "$OSHBX_CFG/plugins/docker-mc.d"
  printf 'instruct Nothing.\n' >"$OSHBX_CFG/plugins/docker-mc.d/10-x.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_output --partial 'plugins/docker-mc.d names no plugin: rename it to <plugin>.d or remove it'
  run grep -E 'docker-mc\.d$' <<<"$output"
  assert_failure
  # A command that loads the plugins warns once too.
  export MOCK_PROFILES=1
  local diag_out
  diag_out="$(oshbx "$BATS_TEST_TMPDIR" diagnose 2>&1 || true)"
  assert_equal 1 "$(grep -c 'docker-mc.d names no plugin' <<<"$diag_out")"
}

@test "configuration: What disable removes (The default turned off): config names claude nowhere afterwards" {
  use_bundled plugin claude
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable claude
  assert_success
  assert_file_contains "$OSHBX_CFG/config" '^harness=$'
  run grep -F claude "$OSHBX_CFG/config"
  assert_failure
}

@test "configuration: The saved state of a plugin turned off (The saved state stays): disable says that what it saved stays and comes back, and the copy is still there" {
  use_bundled plugin claude
  saved_state proj /sandbox/.local/share/claude
  run oshbx "$BATS_TEST_TMPDIR" plugins disable claude
  assert_success
  assert_output --partial 'what oshbx saved for claude stays and comes back when claude is turned on again'
  assert_file_exists "$(archive_of proj /sandbox/.local/share/claude)"
}

@test "configuration: The plugins that are on (A plugin of the user's first in the line): the hooks of the bundled plugin run before those of the plugin of the folder" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=skills\n' >"$OSHBX_CFG/config"
  # shellcheck disable=SC2016  # the stub runs this
  write_plugin mine <<'PLUGIN'
mine_push_post() { echo "hook of mine" >>"$MOCK_LOG"; }
PLUGIN
  printf 'plugins=mine skills\n' >"$OSHBX_CFG/config"
  mkdir -p -- "$HOME/.agents/skills/x"
  echo a skill >"$HOME/.agents/skills/x/SKILL.md"
  run oshbx "$d" push
  assert_success
  run grep -n -E 'copy-in/skills|hook of mine' "$MOCK_LOG"
  assert_success
  assert_line --index 0 --regexp '^[0-9]+:openshell sandbox upload [^ ]+ [^ ]+/copy-in/skills '
  assert_line --index 1 --regexp '^[0-9]+:hook of mine$'
}

@test "configuration: oshbx never writes there (A comment kept): a comment above the plugins= line is still there, above the line" {
  mkdir -p -- "$OSHBX_CFG"
  printf '# the plugins\nplugins=docker\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes pass
  assert_success
  assert_equal '# the plugins
plugins=docker pass' "$(cat -- "$OSHBX_CFG/config")"
}

@test "configuration: oshbx never writes there (A trailing comment kept): plugins=docker pass # main ones, where the line was" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'base=alpine\nplugins=docker # main ones\ncredential=pass\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes pass
  assert_success
  assert_equal 'base=alpine
plugins=docker pass # main ones
credential=pass' "$(cat -- "$OSHBX_CFG/config")"
}

@test "configuration: oshbx never writes there (A word that is no name): enable leaves a word that is no name out of the line and says so" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=opencode,pass docker\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mise
  assert_success
  assert_output --partial 'left out of plugins=, as it is no name: opencode,pass'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker mise$'
}

@test "configuration: An unknown setting stops oshbx (The plugins words on a broken config): enable stops on the unknown setting and writes nothing" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'aget=claude\nplugins=docker\n' >"$OSHBX_CFG/config"
  for words in 'enable --yes mise' 'disable docker' 'harness default claude'; do
    read -r -a w <<<"$words"
    run oshbx "$BATS_TEST_TMPDIR" plugins "${w[@]}"
    assert_failure
    assert_output --partial 'unknown setting aget'
    assert_output --partial "$OSHBX_CFG/config"
  done
  assert_equal 'aget=claude
plugins=docker' "$(cat -- "$OSHBX_CFG/config")"
}

@test "configuration: An unknown setting stops oshbx (A setting twice): two harness= lines stop oshbx, which names the key and the file" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG"
  printf 'harness=claude\nharness=opencode\nplugins=docker\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" push
  assert_failure
  assert_output --partial "the setting harness is there twice in $OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
}

@test "configuration: The names enable refuses (A second driver): enabling podman with docker on names the two and writes nothing" {
  use_bundled plugin docker
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes podman
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'docker'
  assert_output --partial 'podman'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=docker$'
}

@test "configuration: The names enable refuses (A directory that is no plugin): a directory with none of the six files is refused, and config doesn't name it" {
  mkdir -p -- "$OSHBX_CFG/plugins/empty"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes empty
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'plugin.conf'
  run grep -F empty "$OSHBX_CFG/config"
  assert_failure
  refute_output --partial 'enabled empty'
}
