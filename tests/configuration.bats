#!/usr/bin/env bash
# shellcheck shell=bats
# Bats isolates each @test in a subshell, so SC2030/SC2031 export warnings are false positives.
# shellcheck disable=SC2030,SC2031
load 'test_helper'
setup() { common_setup; }

two_agents() {
  ready proj
  stub_agent claude claude
  stub_agent opencode opencode
  agent_binary claude 'echo claude >"$OSHBX_TEST_ROOT/ran"'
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

@test "configuration: No agent can be chosen (None on): oshbx stops and names the agents folder" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  git -C "$d" commit -q --allow-empty -m init
  use_bundled base alpine
  run oshbx "$d"
  assert_failure
  assert_output --partial "no agent is on: put one into $OSHBX_CFG/agents"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "no agent is on: put one into $OSHBX_CFG/agents"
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
  OSHBX_CFG="$HOME/.config/oshbx"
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
  assert_output --partial "==> state is $st/oshbx-sync; config is $XDG_CONFIG_HOME/oshbx;"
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
  assert_output --partial 'no compute driver plugin is on and config sets neither from= nor template='
  run oshbx "$d" diagnose
  assert_failure
  assert_output --partial 'FAIL  driver:'

  # With image layers and no builder driver, rebuild names image layers.
  mkdir -p -- "$OSHBX_CFG/plugins/layered/image"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/layered/image/Dockerfile"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'image layers require a driver plugin that builds images'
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
  assert_output --partial 'external volume mounts (oshbx_mount) require a driver plugin that supports volumes'
  rm -rf -- "$OSHBX_CFG/plugins/mnt"

  # With from= set (and oshbx_persist present), diagnose and session succeed without a docker call and without --driver-config-json.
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
  assert_output --partial 'FAIL  template: template= cannot be used with plugins/docker'
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'template= cannot be used with plugins/docker'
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
  # The setting is on, as far as git is concerned: oshbx alone reads the local configuration.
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
