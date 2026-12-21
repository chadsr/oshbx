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
  assert_line 'ok    harnesses: opencode'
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
  assert_line --regexp '^- +off +- +mine +'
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

@test "configuration: The configuration state is in config (Another machine): a copy of the configuration folder gives the same plugins on and the same default where oshbx is installed in another place" {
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
  run env HOME="$home2" XDG_CONFIG_HOME="$home2/.config" XDG_STATE_HOME="$home2/.local/state" \
    bash -c 'cd -- "$1" && bash "$2" plugins' _ "$BATS_TEST_TMPDIR" "$root2/oshbx"
  assert_success
  assert_equal "${here//"$OSHBX_CFG"/"$other"}" "$output"
  run env HOME="$home2" XDG_CONFIG_HOME="$home2/.config" XDG_STATE_HOME="$home2/.local/state" \
    bash -c 'cd -- "$1" && bash "$2" diagnose' _ "$d" "$root2/oshbx"
  assert_output --partial 'ok    harnesses: a'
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

@test "configuration: Checks on names and files (No plugin file): a directory with none of the five files stops oshbx, which names it, and plugin.sh alone is a plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/one"
  printf '# notes\n' >"$OSHBX_CFG/plugins/one/README.md"
  plugins_on one
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin one in $OSHBX_CFG/plugins/one has no plugin.sh, image/, network.yaml, sandbox.sh or profile.yaml"
  rm -- "$OSHBX_CFG/plugins/one/README.md"
  : >"$OSHBX_CFG/plugins/one/plugin.sh"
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
  assert_line --regexp -- "- +on +- +mise +$OSHBX_CFG/plugins/mise\$"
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
  assert_line --regexp '^- +on +- +docker +bundled$'
  assert_line --regexp '^credential +on +auto +pass +bundled$'
  assert_line --regexp '^harness +on +auto +opencode +bundled$'
  assert_equal 3 "$(grep -c ' on ' <<<"$output")"
}

@test "configuration: The enable command (A plugin of the user's): enable writes the name of a directory of the folder, and the next run loads it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the plugin ran"; }
PLUGIN
  plugins_off mine
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine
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
  assert_line --regexp '^- +off +- +docker +bundled$'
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
  assert_output '==> disabled mise'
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

@test "configuration: The disable command (The provider stays): config doesn't name anthropic, the provider is still there, and one line gives the command that deletes it" {
  mkdir -p -- "$OSHBX_TEST_SBOX"
  touch "$OSHBX_TEST_SBOX/provider-anthropic"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable anthropic
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable anthropic
  assert_success
  assert_line '==> disabled anthropic'
  assert_line 'NOTE: OpenShell still holds provider anthropic: openshell provider delete anthropic'
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
  assert_file_exists "$OSHBX_TEST_SBOX/provider-anthropic"
  assert_not_called 'openshell provider delete'
}

@test "configuration: The disable command (No provider): with a plugin that has no profile, or a provider that OpenShell doesn't hold, no line tells of a provider" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable anthropic docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable anthropic docker
  assert_success
  assert_output '==> disabled anthropic
==> disabled docker'
  refute_output --partial 'NOTE'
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
  assert_line --index 0 'GROUP     ON   DEFAULT NAME                 FROM'
  assert_line --regexp '^harness +off +- +claude +bundled$'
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
  assert_line --regexp '^- +on +- +docker +bundled$'
  assert_line --regexp "^- +on +- +mine +$OSHBX_CFG/plugins/mine\$"
  assert_line --regexp '^- +off +- +podman +bundled$'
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
  assert_line --regexp "^harness +on +auto +codex +$OSHBX_CFG/plugins/codex\$"
}

@test "configuration: The overview (One that replaces a bundled plugin): the plugin has one line, which says on and gives the path of its directory" {
  use_bundled plugin mise
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp "^- +on +- +mise +$OSHBX_CFG/plugins/mise\$"
  assert_equal 1 "$(grep -c ' mise ' <<<"$output")"
}

@test "configuration: A group's listing (The harnesses): oshbx plugins harness prints a line for claude and one for opencode, and none for docker" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins harness
  assert_success
  assert_line --index 0 'GROUP     ON   DEFAULT NAME                 FROM'
  assert_line --regexp '^harness +off +- +claude +bundled$'
  assert_line --regexp '^harness +off +- +opencode +bundled$'
  refute_output --partial docker
  run oshbx "$BATS_TEST_TMPDIR" plugins credential
  assert_success
  assert_line --regexp '^credential +off +- +pass +bundled$'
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
  assert_line --regexp '^credential +on +auto +pass +bundled$'
  assert_line --regexp '^- +on +- +docker +bundled$'
  # A default whose plugin is off still says set.
  plugins_off claude
  rm -rf -- "$OSHBX_CFG/plugins/claude"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^harness +off +set +claude +bundled$'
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
  printf 'if then\noshbx_harness opencode\n' >"$BATS_TEST_TMPDIR/broken/plugin.sh"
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
  assert_line --index 0 'GROUP     ON   DEFAULT NAME                 FROM'
}

@test "configuration: plugins runs before the plugins load (A tree without the bundled folders): the overview is the header alone, and enable refuses a name" {
  local src="$BATS_TEST_TMPDIR/src"
  mkdir -p -- "$src/lib"
  cp -- "$ROOT/oshbx" "$src/"
  cp -R -- "$ROOT/lib/oshbx" "$src/lib/"
  run bash -c 'cd -- "$1" && bash "$2" plugins' _ "$BATS_TEST_TMPDIR" "$src/oshbx"
  assert_success
  assert_output 'GROUP     ON   DEFAULT NAME                 FROM'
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
  assert_line --regexp '^credential +on +set +pass +bundled$'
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
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable <harness>'"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable <harness>'"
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
  # shellcheck disable=SC2034  # oshbx reads it as a global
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
  assert_line "ERROR: no harness is on: run 'oshbx plugins enable <harness>'"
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
  assert_output --partial 'ok    harnesses: claude'
  assert_output --partial 'ok    docker'
}

@test "configuration: The settings of config (A comment after the names): the comment is not part of the names" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'plugins=claude docker # for work\n' >"$OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_output --partial 'ok    harnesses: claude'
  assert_output --partial 'ok    docker'
}

@test "configuration: $(from=) or $(template=), not both (Both): oshbx stops, names config and says that the two can't be set together" {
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
  cat >>"$OSHBX_CFG/plugins/a/plugin.sh" <<'PLUGIN'
oshbx_persist /sandbox/.local/share/a
PLUGIN
  harness_binary a 'true'
  # Hide docker from PATH to prove that the core runs without a docker binary.
  eval 'command() { [[ "$1 $2" != "-v docker" ]] || return 1; builtin command "$@"; }'
  export -f command

  # Without a driver plugin, and without from= or template=, rebuild and diagnose fail.
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_failure
  assert_line "FAIL  driver: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"

  # Image layers without a builder driver.
  mkdir -p -- "$OSHBX_CFG/plugins/layered/image"
  plugins_on layered
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/layered/image/Dockerfile"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: image layers require a driver plugin that builds images: run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"
  plugins_off layered
  rm -rf -- "$OSHBX_CFG/plugins/layered"

  # With from= set, oshbx_mount still fails without a volume driver.
  printf 'from=ghcr.io/example/sandbox:latest\nplugins=a\n' >"$OSHBX_CFG/config"
  write_plugin mnt <<'PLUGIN'
oshbx_mount shared-vol /mnt/shared ro
PLUGIN
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: external volume mounts (oshbx_mount) require a driver plugin that supports volumes: run 'oshbx plugins enable <plugin>'"
  plugins_off mnt

  # With from= alone, diagnose and a session succeed without calling docker.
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
