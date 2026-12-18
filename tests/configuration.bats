#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

two_agents() {
  ready proj
  stub_agent claude claude
  stub_agent opencode opencode
  # shellcheck disable=SC2016  # the stub runs this
  agent_binary claude 'echo claude >"$OSHBX_TEST_ROOT/ran"'
  # shellcheck disable=SC2016  # the stub runs this
  agent_binary opencode 'echo opencode >"$OSHBX_TEST_ROOT/ran"'
}
snapshot() {
  (
    cd -- "$1" && find oshbx | LC_ALL=C sort | while IFS= read -r p; do
      printf '%s %s %s %s\n' "$(file_kind "$p")" "$(file_mode "$p")" "$p" "$(readlink "$p" || true)"
    done
    find oshbx -type f -print0 | while IFS= read -r -d '' f; do sha256sum "$f"; done | LC_ALL=C sort -k2
  )
}
@test "configuration: One configuration folder (What is on): an agent and a plugin in the folder are on, and nothing else is" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent opencode
  write_plugin mise <<'PLUGIN'
mise_push_post() { log "the mise plugin ran"; }
PLUGIN
  run oshbx "$d" diagnose
  assert_success
  assert_line 'ok    agents: opencode'
  run bash -c 'find "$1" -mindepth 1 -maxdepth 2 -type d | LC_ALL=C sort' _ "$OSHBX_CFG"
  assert_success
  assert_equal "$(printf '%s\n' "$OSHBX_CFG/agents" "$OSHBX_CFG/agents/opencode" "$OSHBX_CFG/bases" \
    "$OSHBX_CFG/bases/alpine" "$OSHBX_CFG/plugins" "$OSHBX_CFG/plugins/docker" "$OSHBX_CFG/plugins/mise")" "$output"
}

@test "configuration: Every directory is on (Turned off by removal): a plugin removed from the folder is not loaded by the next run" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the plugin ran"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial '==> the plugin ran'
  rm -rf -- "$OSHBX_CFG/plugins/mine"
  run oshbx "$d" push
  assert_success
  refute_output --partial 'the plugin ran'
}

@test "configuration: Every directory is on (Name order): the hooks of the plugin a run before those of the plugin b" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin b <<'PLUGIN'
b_push_post() { log "hook of b"; }
PLUGIN
  write_plugin a <<'PLUGIN'
a_push_post() { log "hook of a"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  run grep -E '^==> hook of' <<<"$output"
  assert_success
  assert_line --index 0 '==> hook of a'
  assert_line --index 1 '==> hook of b'
}

@test "configuration: oshbx writes nothing there (A setup and a session): oshbx writes nothing in the configuration folder" {
  local d="$BATS_TEST_TMPDIR/proj" before
  ready proj
  stub_agent a a
  agent_binary a 'true'
  export MOCK_PROFILES=1
  before="$(snapshot "$XDG_CONFIG_HOME")"
  run oshbx "$d" setup
  assert_success
  run oshbx "$d"
  assert_success
  assert_equal "$before" "$(snapshot "$XDG_CONFIG_HOME")"
}

@test "configuration: Names and files are checked (A name that is not allowed): oshbx stops, names the directory and states the rule" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/My_Tool"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "not a name for a plugin: plugins/My_Tool"
  assert_output --partial 'a lowercase letter, then lowercase letters, digits and -'
}

@test "configuration: Names and files are checked (No plugin file): an agent directory without plugin.sh stops oshbx, which names it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/agents/one"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the agent one has no plugin.sh in $OSHBX_CFG/agents/one"
}

@test "configuration: A link whose target is gone (A dangling link): a plugin that links to a path that does not exist stops oshbx, which names it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins"
  ln -s "$BATS_TEST_TMPDIR/gone" "$OSHBX_CFG/plugins/mise"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "plugins/mise is a link whose target is gone"
  assert_output --partial "$OSHBX_CFG/plugins/mise -> $BATS_TEST_TMPDIR/gone"
  assert_output --partial "run 'oshbx plugins disable mise'"
}

@test "configuration: The enable command (Several names): three names are on afterwards, each as a link to the bundled one" {
  local link
  assert_not_exists "$OSHBX_CFG"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable opencode docker pass
  assert_success
  assert_output $'==> enabled opencode\n==> enabled docker\n==> enabled pass'
  for link in agents/opencode plugins/docker plugins/pass; do
    assert_equal 'symbolic link' "$(file_kind "$OSHBX_CFG/$link")"
    assert_equal "$(real_path "$ROOT/$link")" "$(readlink -- "$OSHBX_CFG/$link")"
  done
}

@test "configuration: The enable command (A name that is not allowed): oshbx exits with status 1 and states the rule of a name" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable My_Tool
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'not a name for an agent or a plugin: My_Tool (a lowercase letter, then lowercase letters, digits and -)'
  assert_not_exists "$OSHBX_CFG"
}

@test "configuration: The names enable refuses (On already): a name that is on is reported and left as it is, with status 0" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  assert_output '==> docker is on already'
  assert_equal "$(real_path "$ROOT/plugins/docker")" "$(readlink -- "$OSHBX_CFG/plugins/docker")"
  # A directory of the user's turns on too.
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine
  assert_success
  assert_output '==> mine is on already'
  assert_equal directory "$(file_kind "$OSHBX_CFG/plugins/mine")"
}

@test "configuration: The names enable refuses (No such name): oshbx exits with status 1, names the name, points to oshbx plugins, and links nothing" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker nothere
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: no bundled agent or plugin is called nothere (oshbx plugins lists them)"
  assert_not_exists "$OSHBX_CFG/plugins"
}

@test "configuration: The names enable refuses (A link whose target is gone): oshbx exits with status 1 and says to disable the link first" {
  mkdir -p -- "$OSHBX_CFG/plugins"
  ln -s "$BATS_TEST_TMPDIR/gone" "$OSHBX_CFG/plugins/mise"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mise
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: plugins/mise is a link whose target is gone: run 'oshbx plugins disable mise' first"
  assert_equal 'symbolic link' "$(file_kind "$OSHBX_CFG/plugins/mise")"
}

@test "configuration: The names enable refuses (A file in the way): oshbx exits with status 1, names the file and leaves it, and the overview says off" {
  mkdir -p -- "$OSHBX_CFG/plugins"
  : >"$OSHBX_CFG/plugins/docker"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +off +docker +bundled$'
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

@test "configuration: The disable command (A link): the link is gone, and the plugin is off at the next run" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  assert_output '==> disabled docker'
  assert_not_exists "$OSHBX_CFG/plugins/docker"
  run oshbx "$d" diagnose
  assert_output --partial 'FAIL  driver: no compute driver plugin is on'
}

@test "configuration: The disable command (A link whose target is gone): the link is gone" {
  mkdir -p -- "$OSHBX_CFG/plugins"
  ln -s "$BATS_TEST_TMPDIR/gone" "$OSHBX_CFG/plugins/mise"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mise
  assert_success
  assert_output '==> disabled mise'
  assert_not_exists "$OSHBX_CFG/plugins/mise"
}

@test "configuration: The names disable refuses (Off already): oshbx says so and exits with status 0" {
  run oshbx "$BATS_TEST_TMPDIR" plugins disable podman
  assert_success
  assert_output '==> podman is off already'
  assert_not_exists "$OSHBX_CFG"
}

@test "configuration: The names disable refuses (A directory of the user's): oshbx exits with status 1, names the directory, says how to remove it, and removes nothing" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker mine
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: plugins/mine is a directory, not a link: oshbx leaves it (remove it with: rm -r -- $OSHBX_CFG/plugins/mine)"
  assert_equal 'symbolic link' "$(file_kind "$OSHBX_CFG/plugins/docker")"
  assert_file_exists "$OSHBX_CFG/plugins/mine/plugin.sh"
}

@test "configuration: Bundled agents and plugins are off until enabled (Nothing in the folder): the overview says off for every bundled one, and on for none" {
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --index 0 'TYPE    ON    NAME                     FROM'
  assert_output --partial 'agent   off   claude                   bundled'
  run grep ' on ' <<<"$output"
  assert_failure
}

@test "configuration: Bundled agents and plugins are off until enabled (Enabled): plugins/docker is a link to the bundled one, and the next run loads the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  assert_equal "$(real_path "$ROOT/plugins/docker")" "$(readlink -- "$OSHBX_CFG/plugins/docker")"
  run oshbx "$d" diagnose
  assert_success
  assert_output --partial 'ok    docker'
}

@test "configuration: The overview (On and off): an enabled one and a directory of the user's say on, and the others off and bundled" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  write_plugin mine <<'PLUGIN'
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^plugin +on +docker +bundled$'
  assert_line --regexp "^plugin +on +mine +$OSHBX_CFG/plugins/mine\$"
  assert_line --regexp '^plugin +off +podman +bundled$'
  assert_equal 2 "$(grep -c ' on ' <<<"$output")"
}

@test "configuration: The overview (The order): the agents come first, each kind is in name order, and a name has one line" {
  local kind names list
  # docker then sits in both folders.
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  list="$output"
  run awk '$1 == "plugin" { seen = 1 } $1 == "agent" && seen { exit 1 }' <<<"$list"
  assert_success
  for kind in agent plugin; do
    names="$(awk -v k="$kind" '$1 == k { print $3 }' <<<"$list")"
    assert_equal "$(sort <<<"$names")" "$names"
  done
  names="$(awk 'NR > 1 { print $3 }' <<<"$list")"
  assert_equal "$(sort -u <<<"$names")" "$(sort <<<"$names")"
}

@test "configuration: oshbx never writes there (Enable and disable): the configuration folder is as it was, apart from the folder of the link" {
  local before after
  before="$(snapshot "$XDG_CONFIG_HOME" 2>/dev/null)"
  assert_equal '' "$before"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins disable docker
  assert_success
  # Nothing but the two folders remains, both empty.
  after="$(snapshot "$XDG_CONFIG_HOME")"
  assert_equal '' "$(grep -v -E '^directory [0-7]+ oshbx(/plugins)? $' <<<"$after")"
  assert_equal 2 "$(grep -c . <<<"$after")"
  assert_equal '' "$(ls -A -- "$OSHBX_CFG/plugins")"
}

@test "configuration: plugins runs before the plugins load (A plugin that fails to load): disable removes a plugin whose plugin.sh fails to load" {
  mkdir -p -- "$BATS_TEST_TMPDIR/broken" "$OSHBX_CFG/plugins"
  printf 'if then\n' >"$BATS_TEST_TMPDIR/broken/plugin.sh"
  ln -s "$BATS_TEST_TMPDIR/broken" "$OSHBX_CFG/plugins/broken"
  run oshbx "$BATS_TEST_TMPDIR" pull
  assert_failure
  assert_output --partial 'syntax error'
  run oshbx "$BATS_TEST_TMPDIR" plugins disable broken
  assert_success
  assert_output '==> disabled broken'
  assert_not_exists "$OSHBX_CFG/plugins/broken"
}

@test "configuration: plugins runs before the plugins load (A setting that stops oshbx): a config with an unknown setting doesn't stop the overview" {
  mkdir -p -- "$OSHBX_CFG"
  printf 'aget=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --index 0 'TYPE    ON    NAME                     FROM'
}

@test "configuration: plugins runs before the plugins load (A tree without the bundled folders): the overview is the header alone, and enable refuses a name" {
  local src="$BATS_TEST_TMPDIR/src"
  mkdir -p -- "$src/lib"
  cp -- "$ROOT/oshbx" "$src/"
  cp -R -- "$ROOT/lib/oshbx" "$src/lib/"
  run bash -c 'cd -- "$1" && bash "$2" plugins' _ "$BATS_TEST_TMPDIR" "$src/oshbx"
  assert_success
  assert_output 'TYPE    ON    NAME                     FROM'
  run bash -c 'cd -- "$1" && bash "$2" plugins enable docker' _ "$BATS_TEST_TMPDIR" "$src/oshbx"
  assert_failure
  assert_output "ERROR: no bundled agent or plugin is called docker (oshbx plugins lists them)"
}

@test "configuration: The config file (A default agent is set): a session without an agent word runs the agent config names" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'agent=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: An unknown setting stops oshbx (A misspelt setting): oshbx stops and names aget in config" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG"
  printf 'aget=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "unknown setting aget in $OSHBX_CFG/config"
}

@test "configuration: The agent named in config (Named and on): oshbx runs the agent config names, of two that are on" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'agent=opencode\n' >"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal opencode "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: The agent named in config (Named and not on): oshbx stops and says that the claude agent is not on" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  agent_binary a 'true'
  printf 'agent=claude\n' >"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_failure
  assert_output --partial 'the claude agent that config names is not on'
  assert_output --partial "run 'oshbx plugins enable claude'"
}

@test "configuration: The only agent (One agent on): oshbx runs the only agent that is on" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  rm -rf -- "$OSHBX_CFG/agents/a" "$OSHBX_CFG/agents/opencode"
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
}

@test "configuration: No agent can be chosen (Two agents and no setting): oshbx stops and prints oshbx claude and oshbx opencode" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  rm -rf -- "$OSHBX_CFG/agents/a"
  run oshbx "$d"
  assert_failure
  assert_line '  oshbx claude'
  assert_line '  oshbx opencode'
  assert_output --partial "agent= in $OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'two agents or more are on and config names none'
  assert_not_called '^docker build'
}

@test "configuration: No agent can be chosen (None on): oshbx stops and says to run oshbx plugins enable" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  git -C "$d" commit -q --allow-empty -m init
  use_bundled base alpine
  run oshbx "$d"
  assert_failure
  assert_line "ERROR: no agent is on: run 'oshbx plugins enable <agent>'"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no agent is on: run 'oshbx plugins enable <agent>'"
  assert_not_called '^docker build'
}

@test "configuration: Commands that need no agent (A stop with no agent): the stop runs, and so do push, pull, discard and prune" {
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

@test "configuration: The config file (A comment after the value): the comment and the blanks are not part of the value" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents
  printf 'agent=claude # the agent to run\nbase=alpine   \n' >"$OSHBX_CFG/config"
  run oshbx "$d"
  assert_success
  assert_equal claude "$(cat "$OSHBX_TEST_ROOT/ran")"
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
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  cat >>"$OSHBX_CFG/agents/a/plugin.sh" <<'PLUGIN'
oshbx_persist /sandbox/.local/share/a data
PLUGIN
  agent_binary a 'true'
  # Hide docker from PATH to prove that the core runs without a docker binary.
  eval 'command() { [[ "$1 $2" != "-v docker" ]] || return 1; builtin command "$@"; }'
  export -f command

  # Without a driver plugin and without from=/template=, rebuild and diagnose fail with a clear message.
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"
  run oshbx "$d" diagnose
  assert_failure
  assert_line "FAIL  driver: no compute driver plugin is on and config sets neither from= nor template=; run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"

  # With image layers and no builder driver, rebuild names image layers.
  mkdir -p -- "$OSHBX_CFG/plugins/layered/image"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/layered/image/Dockerfile"
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: image layers require a driver plugin that builds images: run 'oshbx plugins enable <plugin>', or set from= or template= in $OSHBX_CFG/config"
  rm -rf -- "$OSHBX_CFG/plugins/layered"

  # Setting both from= and template= fails at config read time.
  printf 'from=ghcr.io/example/sandbox:latest\ntemplate=my-tmpl\n' >"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'from= and template= cannot both be set'

  # With from= set, oshbx_mount still fails without a volume driver.
  printf 'from=ghcr.io/example/sandbox:latest\n' >"$OSHBX_CFG/config"
  write_plugin mnt <<'PLUGIN'
oshbx_mount shared-vol /mnt/shared ro
PLUGIN
  run oshbx "$d" rebuild
  assert_failure
  assert_line "ERROR: external volume mounts (oshbx_mount) require a driver plugin that supports volumes: run 'oshbx plugins enable <plugin>'"
  rm -rf -- "$OSHBX_CFG/plugins/mnt"

  # With from= set and oshbx_persist present, diagnose and session succeed without a docker call and without a driver-config flag.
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

  printf 'template=my-tmpl\n' >"$OSHBX_CFG/config"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create --detach --template my-tmpl "
  assert_not_called '^docker '
}

@test "configuration: Driverless mode: template= with plugins/docker is refused before anything is deleted" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  printf 'template=my-tmpl\n' >"$OSHBX_CFG/config"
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
  stub_agent a a
  agent_binary a 'true'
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
