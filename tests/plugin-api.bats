#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

layer_plugin() {
  local name="$1"
  mkdir -p -- "$OSHBX_CFG/plugins/$name/image"
  printf '# shellcheck shell=bash\n' >"$OSHBX_CFG/plugins/$name/plugin.sh"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/$name/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/$name/image/${name}-marker"
  printf '  %s_download:\n    name: %s\n    endpoints: []\n    binaries: []\n' "$name" "$name" \
    >"$OSHBX_CFG/plugins/$name/network.yaml"
}
hooks_of_the_core() {
  local lib="$ROOT/lib/oshbx"
  {
    grep -hvE '^[[:space:]]*#' "$OSHBX" "$lib"/*.sh | grep -oE '(run_hook|capture_hook) [a-z_]+' | awk '{print $2}'
    grep -ohE '_(checkouts|secret)"' "$lib"/*.sh | tr -d '_"'
  } | LC_ALL=C sort -u
}
# The plugin podman, which names podman as its compute driver.
podman_plugin() {
  ready proj
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  export MOCK_GATEWAY_DRIVER=podman
  write_plugin podman <<'PLUGIN'
oshbx_driver podman
PLUGIN
}

@test "plugin-api: Anatomy of an agent or plugin (The minimum): a directory with only plugin.sh loads, and no layer is built for it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin bare </dev/null
  run oshbx "$d" rebuild
  assert_success
  run grep -c '^docker build --' "$MOCK_LOG"
  assert_success
  assert_output 1
  run grep -c 'docker build context: bare' "$MOCK_LOG"
  assert_failure
}

@test "plugin-api: Anatomy of an agent or plugin (Everything): with sandbox.sh, image/ and network.yaml, its layer is built and its rules join the policy" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  layer_plugin tools
  cat >"$OSHBX_CFG/plugins/tools/sandbox.sh" <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_tools() { echo "tools ran with $1" >&2; }
SANDBOX
  cat >>"$OSHBX_CFG/plugins/tools/plugin.sh" <<'PLUGIN'
tools_push_post() { rsh tools /sandbox/repo; }
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  run grep -c -- '--build-arg BASE=oshbx-base:' "$MOCK_LOG"
  assert_success
  assert_output 1
  run grep 'docker build context: tools-marker' "$MOCK_LOG"
  assert_success
  run grep -c '^  tools_download:$' "$(assembled_policy)"
  assert_success
  assert_output 1
  run oshbx "$d" push
  assert_success
  assert_output --partial "tools ran with $OSHBX_TEST_ROOT/repo"
}

@test "plugin-api: The plugin file only declares (Two commands skip it): ls and halt source no plugin.sh" {
  local marker="$BATS_TEST_TMPDIR/sourced"
  write_plugin mine <<PLUGIN
touch "$marker"
PLUGIN
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" ls
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" halt
  assert_success
  assert_not_exists "$marker"
}

@test "plugin-api: The plugin file only declares (Every other command loads it): before anything else is done, even where the command stops at once" {
  local marker="$BATS_TEST_TMPDIR/sourced" cmd
  write_plugin mine <<PLUGIN
touch "$marker"
PLUGIN
  export MOCK_PROFILES=1
  for cmd in push pull stop rebuild discard; do
    rm -f -- "$marker"
    run bash -c 'cd -- "$1" && bash "$2" "$3" "$4/$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$cmd" "$BATS_TEST_TMPDIR"
    assert_file_exists "$marker"
  done
  for cmd in setup diagnose; do
    rm -f -- "$marker"
    run bash -c 'cd -- "$1" && bash "$2" "$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$cmd"
    assert_file_exists "$marker"
  done
  ready proj
  write_plugin mine <<PLUGIN
touch "$marker"
PLUGIN
  agent_binary a 'true'
  run oshbx "$BATS_TEST_TMPDIR/proj"
  assert_success
  assert_file_exists "$marker"
}

@test "plugin-api: An agent registers its command (A command with arguments): oshbx <agent> runs it with its arguments" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent a a --sandbox --verbose
  agent_binary a 'printf "%s" "$*" >"$OSHBX_TEST_ROOT/args"'
  run oshbx "$d" a
  assert_success
  assert_equal '--sandbox --verbose' "$(cat "$OSHBX_TEST_ROOT/args")"
  printf '# shellcheck shell=bash\noshbx_agent one\noshbx_agent two\n' >"$OSHBX_CFG/agents/a/plugin.sh"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the agent a says twice what its session runs in the sandbox'
  printf '# shellcheck shell=bash\noshbx_agent\n' >"$OSHBX_CFG/agents/a/plugin.sh"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'oshbx_agent: the command the session of a runs is missing'
}

@test "plugin-api: A plugin does not register a command (A plugin calls it): oshbx stops and names the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin tools <<'PLUGIN'
oshbx_agent mine
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the plugin tools calls oshbx_agent: only an agent says what its session runs'
  mkdir -p -- "$OSHBX_CFG/agents/mute"
  printf '# shellcheck shell=bash\n' >"$OSHBX_CFG/agents/mute/plugin.sh"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the agent mute does not say what a session of it runs in the sandbox'
}

@test "plugin-api: Names (A hook is found): oshbx diagnose calls my_tool_diagnose of the plugin my-tool" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  write_plugin my-tool <<'PLUGIN'
my_tool_diagnose() { echo "hook my_tool_diagnose ran"; }
PLUGIN
  run oshbx "$d" diagnose
  assert_output --partial 'hook my_tool_diagnose ran'
}

@test "plugin-api: Declarations (A directory persisted twice): oshbx stops and names the two" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin first <<'PLUGIN'
oshbx_persist /sandbox/.local/share/tools data
PLUGIN
  write_plugin second <<'PLUGIN'
oshbx_persist /sandbox/.local/share/tools state
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'first and second both declare it'
  write_plugin second <<'PLUGIN'
oshbx_persist /sandbox/.local/share/other data
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'oshbx_persist: the volume suffix data is taken: first and second both use it'
  write_plugin second <<'PLUGIN'
oshbx_persist /sandbox/x
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'usage: oshbx_persist DIR SUFFIX'
}

@test "plugin-api: Declarations (A mode that is not allowed): oshbx stops and prints the form oshbx_mount VOLUME DIR [ro]" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin tools <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools rw
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'usage: oshbx_mount VOLUME DIR [ro]'
  write_plugin tools <<'PLUGIN'
oshbx_mount shared-tools
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'usage: oshbx_mount VOLUME DIR [ro]'
  write_plugin tools <<'PLUGIN'
oshbx_mount shared-tools /mnt/tools
PLUGIN
  write_plugin other <<'PLUGIN'
oshbx_mount other-tools /mnt/tools ro
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'both mount a volume there'
}

@test "plugin-api: Sandbox fragments (A plugin's sandbox command): a hook's rsh tools /sandbox/repo runs oshbx_tools with that argument" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin tools <<'PLUGIN'
tools_push_post() { rsh tools /sandbox/repo; }
PLUGIN
  cat >"$OSHBX_CFG/plugins/tools/sandbox.sh" <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_tools() { echo "oshbx_tools got $1, as $(id -un), with set -e" >&2; case $- in *e*) echo "errexit on" >&2 ;; esac; }
SANDBOX
  run oshbx "$d" push
  assert_success
  assert_output --partial "oshbx_tools got $OSHBX_TEST_ROOT/repo,"
  assert_output --partial 'errexit on'
}

@test "plugin-api: Hooks run in name order (Its own plugin): OSHBX_PLUGIN names the plugin the hook belongs to, not the last one loaded" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "hook of $OSHBX_PLUGIN in $OSHBX_PLUGIN_DIR"; }
PLUGIN
  write_plugin zz-last <<'PLUGIN'
zz_last_push_post() { log "hook of $OSHBX_PLUGIN in $OSHBX_PLUGIN_DIR"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_line "==> hook of mine in $OSHBX_CFG/plugins/mine"
  assert_line "==> hook of zz-last in $OSHBX_CFG/plugins/zz-last"
  assert_equal 2 "$(grep -cE '^==> hook of' <<<"$output")"
}

@test "plugin-api: A failing hook ends the command (A hook fails): no later step runs, and the command ends with an error" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { log "the hook began"; return 1; }
PLUGIN
  write_plugin zz-last <<'PLUGIN'
zz_last_push_post() { log "a later hook ran"; }
PLUGIN
  run oshbx "$d" push
  assert_failure
  assert_output --partial '==> the hook began'
  refute_output --partial 'a later hook ran'
  refute_output --partial 'pushed:'
  write_plugin mine <<'PLUGIN'
mine_push_post() { echo "WARNING: not mine today" >&2; return 0; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'pushed:'
}

@test "plugin-api: Captured hooks (A captured hook fails): oshbx warns, leaves out its checkouts, and goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_checkouts() { echo "its output does not count" >&2; false; return 3; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the checkouts hook of plugin mine failed (exit 3); its checkouts are not synced'
  write_plugin mine <<'PLUGIN'
mine_checkouts() { false; echo "it went on" >&2; return 3; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'it went on'
}

@test "plugin-api: session_pre runs for the chosen agent alone (Two agents on): the hooks of the other agents do not run, those of every plugin do" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent a a
  stub_agent b b
  agent_binary a 'true'
  write_plugin one <<'PLUGIN'
a_session_pre() { log "a prepares"; }
b_session_pre() { log "b prepares"; }
PLUGIN
  write_plugin two <<'PLUGIN'
two_session_pre() { log "two prepares"; }
one_session_pre() { log "one prepares"; }
PLUGIN
  run oshbx "$d" a
  assert_success
  assert_line '==> a prepares'
  assert_line '==> one prepares'
  assert_line '==> two prepares'
  refute_output --partial 'b prepares'
  assert_equal '==> a prepares' "${lines[0]}"
  assert_equal '==> one prepares' "${lines[1]}"
  assert_equal '==> two prepares' "${lines[2]}"
}

@test "plugin-api: Removals before installs (Two agents, one path): what one agent removes in push_clean, another installs afterwards in push_post" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  stub_agent a a
  stub_agent b b
  printf '# shellcheck shell=bash\noshbx_agent a\na_push_clean() { sx -- rm -rf -- /sandbox/x; }\n' \
    >"$OSHBX_CFG/agents/a/plugin.sh"
  printf '# shellcheck shell=bash\noshbx_agent b\nb_push_post() { sx -- mkdir -p /sandbox/x; sx -- touch /sandbox/x/c; }\n' \
    >"$OSHBX_CFG/agents/b/plugin.sh"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/x/c"
}

@test "plugin-api: push_post is part of what was sent (A file added by a plugin): it is in the tree recorded as the base of the next pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { sx -- touch "$TARGET/added"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_equal "$(wt_tree "$(sb "$d")")" "$(state_of "$d" base_tree)"
  assert_file_exists "$(sb "$d")/added"
}

@test "plugin-api: push_all_post (After every checkout): it runs once, after the last extra checkout, with CHECKOUTS holding them" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store" out
  local -a hits
  ready proj a
  git init -q -b main "$store"
  echo spec >"$store/s.md"
  git -C "$store" add s.md
  git -C "$store" commit -qm init
  write_plugin mine <<'PLUGIN'
mine_checkouts() { printf 'one\t%s\t/sandbox/mine-one\n' "$STORE"; }
mine_push_all_post() { log "all pushed (${#CHECKOUTS[@]}): ${CHECKOUTS[0]}"; }
PLUGIN
  export STORE="$store"
  run oshbx "$d" push
  assert_success
  out="$output"
  assert_output --partial '==> all pushed (1): mine'
  run grep -c '^==> all pushed (' <<<"$out"
  assert_success
  assert_output 1
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").mine-one.env"
  run grep -n -E '^==> (all pushed|push .*:/sandbox/mine-one)' <<<"$out"
  assert_success
  mapfile -t hits <<<"$output"
  [[ "${#hits[@]}" == 2 ]] &&
    [[ "${hits[0]}" == *':==> push '*':/sandbox/mine-one '* && "${hits[1]}" == *':==> all pushed'* ]]
}

@test "plugin-api: Setup hooks (A credential provided first): a plugin that must provide a credential runs its setup_pre before the first profile is imported" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  write_plugin mine <<'PLUGIN'
mine_setup_pre() { log "the credential is in place"; }
mine_setup_post() { log "setup_post ran"; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$d" setup
  assert_success
  run grep -n -E '^==> ' <<<"$output"
  assert_success
  assert_output --regexp $'^1:==> the credential is in place\n2:==> profile import: one\n3:==> provider update: one\n4:==> profile import: two\n5:==> provider update: two\n6:==> setup_post ran\n7:==> setup done'
}

@test "plugin-api: The image check hook (One call per build): image_built runs once on the final image, whatever the number of layers" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  layer_plugin one
  layer_plugin two
  cat >>"$OSHBX_CFG/plugins/two/plugin.sh" <<'PLUGIN'
two_image_built() { echo "docker run --rm --network none $IMAGE two --version" >>"$MOCK_LOG"; log "two checked"; }
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  run grep -c '^==> two checked' <<<"$output"
  assert_success
  assert_output 1
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox two --version$'
  run grep -c -- '--network none oshbx-sandbox git --version' "$MOCK_LOG"
  assert_success
  assert_output 1
}

@test "plugin-api: The diagnose hook (A plugin's link fails): oshbx diagnose ends with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  write_plugin mine <<'PLUGIN'
mine_diagnose() { echo "ok    something"; echo "FAIL  its tool: install it"; DIAG_FAILED=1; }
PLUGIN
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'ok    something'
  assert_line 'FAIL  its tool: install it'
  assert_line 'a link failed: fix it, then run oshbx diagnose again'
}

@test "plugin-api: What a hook may read (The chosen agent): AGENT is the agent of the session, and CMD is session" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent claude claude
  agent_binary claude 'true'
  printf '# shellcheck shell=bash\noshbx_agent claude\n' >"$OSHBX_CFG/agents/claude/plugin.sh"
  cat >>"$OSHBX_CFG/agents/claude/plugin.sh" <<'PLUGIN'
claude_session_pre() {
  log "AGENT=$AGENT CMD=$CMD SANDBOX_NAME=$SANDBOX_NAME TOP=$TOP TARGET=$TARGET STATE=$STATE WORK=$WORK"
}
claude_push_post() { log "in a push: AGENT='$AGENT' CMD=$CMD CHECKOUTS=${#CHECKOUTS[@]}"; }
PLUGIN
  run oshbx "$d" claude
  assert_success
  assert_output --partial "AGENT=claude CMD=session SANDBOX_NAME=$(sb_name "$d") TOP=$d TARGET=/sandbox/proj"
  assert_output --partial "STATE=$OSHBX_STATE_DIR/$(sb_name "$d").env WORK=$TMPDIR/oshbx/work."
  run oshbx "$d" push
  assert_output --partial "in a push: AGENT='' CMD=push CHECKOUTS=0"
}

@test "plugin-api: Helpers (A message for the user): log prints ==> tools installed" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() {
  log "tools installed"
  work_dir
  sx -- echo "sx ran"
  up "$OSHBX_CFG/plugins/mine" /sandbox/.config --no-git-ignore
  down /sandbox/.config/mine/plugin.sh "$WORK/plugin.sh"
  log "downloaded $(clean <"$WORK/plugin.sh" | head -1)"
  cp_follow "$OSHBX_CFG/plugins" mine "$WORK/staged"
  log "staged $(ls "$WORK/staged/mine")"
}
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_line '==> tools installed'
  assert_output --partial 'sx ran'
  assert_output --partial '==> downloaded mine_push_post() {'
  assert_output --partial '==> staged plugin.sh'
  assert_file_exists "$OSHBX_TEST_ROOT/.config/mine/plugin.sh"
}

@test "plugin-api: Helpers (A directory of the host): SANDBOXDIR/NAME holds the entries named, and nothing else" {
  local d="$BATS_TEST_TMPDIR/proj" cfg="$BATS_TEST_TMPDIR/host/mine" n
  project proj a
  n="$(sb_name "$d")"
  mkdir -p -- "$cfg/one" "$cfg/three"
  printf '1\n' >"$cfg/one/f"
  printf '2\n' >"$cfg/two"
  printf '3\n' >"$cfg/three/f"
  write_plugin mine <<'PLUGIN'
mine_push_post() { oshbx_copy_in "$HOST_MINE" mine /sandbox/.config one two; }
PLUGIN
  export HOST_MINE="$cfg"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/.config/mine/one/f"
  assert_file_exists "$OSHBX_TEST_ROOT/.config/mine/two"
  assert_not_exists "$OSHBX_TEST_ROOT/.config/mine/three"
  assert_file_contains "$MOCK_LOG" "^openshell sandbox exec --no-login-shell $n -- mkdir -p /sandbox/.config$"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox upload $n \\S+/copy-in/mine /sandbox/.config --no-git-ignore$"
  rm -rf -- "$cfg"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_not_called 'openshell sandbox upload .*/copy-in/'
  mkdir -p -- "$cfg/three" "$cfg/one"
  printf '3\n' >"$cfg/three/f"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_not_called 'openshell sandbox upload .*/copy-in/'
  rm -rf -- "$cfg"
  mkdir -p -- "$cfg/empty"
  write_plugin mine <<'PLUGIN'
mine_push_post() { oshbx_copy_in "$HOST_MINE" mine /sandbox/.config; }
PLUGIN
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_not_called 'openshell sandbox upload .*/copy-in/'
}

@test "plugin-api: Helpers (A tool of the layer): oshbx_runs runs <plugin> --version in the final image, and stops oshbx when it does not run" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine <<'PLUGIN'
mine_image_built() { oshbx_runs; }
PLUGIN
  agent_binary a 'true'
  export MOCK_IMAGE_VERIFY_FAIL=mine
  run oshbx "$d"
  assert_failure
  assert_output --partial 'mine --version does not run in oshbx-sandbox, with no network'
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox mine --version$'
  unset MOCK_IMAGE_VERIFY_FAIL
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox mine --version$'
}

@test "plugin-api: The core names no tool (The test suite checks it): it fails when the entry point or a core file names a tool" {
  local lib copy
  lib="${OSHBX%/*}/lib/oshbx"
  run grep -in -E '\<(opencode|claude|docker)\>' "$OSHBX" "$lib"/*.sh
  assert_failure
  assert_output ''
  copy="$BATS_TEST_TMPDIR/lib"
  mkdir -p -- "$copy"
  cp -- "$lib"/*.sh "$copy/"
  echo 'x=claude' >>"$copy/sync.sh"
  run grep -in -E '\<(opencode|claude|docker)\>' "$copy"/sync.sh
  assert_success
  assert_output --partial 'claude'
}

@test "plugin-api: No isolation between plugins (The README says so): its section on writing a plugin states that plugins share one shell with the core" {
  local section
  section="$(sed -n '/^## Writing a plugin/,/^## /p' "${OSHBX%/*}/README.md")"
  [[ -n "$section" ]]
  run grep -i -E 'share one shell|no isolation' <<<"$section"
  assert_success
}

@test "plugin-api: README hooks: the README names every hook the core calls, and the core every hook the README names" {
  local section core readme
  lib="${OSHBX%/*}/lib/oshbx"
  section="$(sed -n '/^## Writing a plugin/,/^## /p' "${OSHBX%/*}/README.md")"
  core="$(hooks_of_the_core)"
  readme="$(grep -oE '^- `[a-z_]+`' <<<"$section" | sed -E 's/^- `//; s/`$//' | LC_ALL=C sort -u)"
  [[ -n "$core" && -n "$readme" ]]
  run comm -23 <(echo "$core") <(echo "$readme")
  assert_success
  assert_output ''
  run comm -13 <(echo "$core") <(echo "$readme")
  assert_success
  assert_output ''
}

@test "plugin-api: A plugins directory of the project changes nothing (A planted directory): a plugins directory of the project, or of the sandbox, is not loaded" {
  local d="$BATS_TEST_TMPDIR/proj" marker="$BATS_TEST_TMPDIR/planted"
  project proj a
  mkdir -p -- "$d/plugins/evil" "$OSHBX_TEST_ROOT/.config/oshbx/plugins/evil"
  echo "touch '$marker'" >"$d/plugins/evil/plugin.sh"
  cp -- "$d/plugins/evil/plugin.sh" "$OSHBX_TEST_ROOT/.config/oshbx/plugins/evil/"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$marker"
}

@test "plugin-api: Declarations (A name with a blank in it): oshbx_mount and oshbx_persist stop oshbx, which names the value" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
oshbx_mount 'shared tools' /mnt/x
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_mount: not a name for a volume: 'shared tools'"
  write_plugin mine <<'PLUGIN'
oshbx_mount shared '/mnt/my tools'
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_mount: not a directory a volume can go at: '/mnt/my tools'"
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/state 'my data'
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_persist: not a name for a volume suffix: 'my data'"
  write_plugin mine <<'PLUGIN'
oshbx_persist '/sandbox/my data' data
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_persist: not a directory a volume can go at: '/sandbox/my data'"
}

@test "plugin-api: Declarations (A name of a compute driver that is not one): oshbx stops and names the value" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
oshbx_driver Docker
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_driver: not a name for a compute driver: 'Docker'"
  write_plugin mine <<'PLUGIN'
oshbx_driver 'pod man'
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_driver: not a name for a compute driver: 'pod man'"
}

@test "plugin-api: A named compute driver (A driver without a name): it provides its own driver hooks, and one it does not define is not there" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/plugins/docker"
  write_plugin mine <<'PLUGIN'
oshbx_driver
mine_driver_image_build() { log "built by mine"; }
PLUGIN
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'the driver plugin mine builds images but is missing a required image hook'
  assert_not_called '^docker '
}

@test "plugin-api: A named compute driver (A plugin without hooks): a session builds the image chain, prepares the volumes and prunes images through that command" {
  local d="$BATS_TEST_TMPDIR/proj"
  podman_plugin
  write_plugin tools <<'PLUGIN'
oshbx_persist /sandbox/.local/share/tools data
PLUGIN
  agent_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^podman build --label oshbx.inputs='
  assert_file_contains "$MOCK_LOG" '^podman volume create '
  assert_file_contains "$MOCK_LOG" '^podman image ls oshbx-base --format {{.Tag}}$'
  assert_not_called '^docker '
}

@test "plugin-api: A named compute driver (The key of the driver configuration): the driver configuration oshbx passes is keyed by that name" {
  local d="$BATS_TEST_TMPDIR/proj" name
  podman_plugin
  write_plugin tools <<'PLUGIN'
oshbx_persist /sandbox/.local/share/tools data
PLUGIN
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create .*--driver-config-json \\{\"podman\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"${name}-data\","
  run grep -c -- '--driver-config-json {"docker"' "$MOCK_LOG"
  assert_failure
}

@test "plugin-api: A named compute driver (A hook of the plugin replaces one): that hook runs in place of the one oshbx provides" {
  local d="$BATS_TEST_TMPDIR/proj"
  podman_plugin
  write_plugin podman <<'PLUGIN'
podman_driver_preflight() { log "the preflight of podman"; }
oshbx_driver podman
podman_driver_volumes_prepare() { log "the volumes of podman"; }
PLUGIN
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial '==> the preflight of podman'
  assert_output --partial '==> the volumes of podman'
  assert_file_contains "$MOCK_LOG" '^podman build '
}

@test "plugin-api: The suffix of a synced directory is oshbx's own (A suffix of oshbx): a plugin that uses it stops oshbx" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/mine checkout
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_persist: a suffix 'checkout' that is checkout or starts with checkout. is oshbx's own"
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/mine checkout.mine
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "oshbx_persist: a suffix 'checkout.mine' that is checkout or starts with checkout. is oshbx's own"
}

@test "plugin-api: Optional plugin.sh: a plugin with only image/ or network.yaml loads, and an empty plugin dir fails" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/plugins/local/image"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/local/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/local/image/local-marker"
  printf '  local_docs:\n    name: local docs\n    endpoints: []\n    binaries: []\n' \
    >"$OSHBX_CFG/plugins/local/network.yaml"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: local-marker$'
  assert_file_contains "$(assembled_policy)" '^  local_docs:$'
  mkdir -p -- "$OSHBX_CFG/plugins/empty"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin empty in $OSHBX_CFG/plugins/empty has no plugin.sh, image/, network.yaml or sandbox.sh"
}

@test "plugin-api: Compute driver: an agent cannot declare a driver, and two driver plugins fail naming both" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/agents/bad"
  printf '# shellcheck shell=bash\noshbx_agent bad\noshbx_driver\n' >"$OSHBX_CFG/agents/bad/plugin.sh"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the agent bad calls oshbx_driver: only a plugin can provide a compute driver'
  rm -rf -- "$OSHBX_CFG/agents/bad"
  write_plugin drv-one <<'PLUGIN'
oshbx_driver
PLUGIN
  write_plugin drv-two <<'PLUGIN'
oshbx_driver
PLUGIN
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two driver plugins are on: drv-one and drv-two both call oshbx_driver'
}
