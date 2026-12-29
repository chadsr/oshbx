#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# The sandbox.sh of plugin $1, from stdin. The plugin remains trusted: a change of sandbox.sh is recorded anew.
sandbox_of() {
  mkdir -p -- "$OSHBX_CFG/plugins/$1"
  cat >"$OSHBX_CFG/plugins/$1/sandbox.sh"
  [[ ! -d "$OSHBX_CFG/plugins/$1" || ! -f "$OSHBX_CFG/config" ]] || trust "$1" || true
}
# A curl that answers as MOCK_CURL_FAIL says, and logs the URL it was asked for.
curl_stub() {
  # shellcheck disable=SC2016  # a conf line keeps its $
  harness_binary curl 'echo "curl $*" >>"$MOCK_LOG"' '[[ -z "${MOCK_CURL_FAIL:-}" ]] || exit 7'
}
# The lines of the instructions file, as the docker mock logged them.
instructions() { sed -n 's/^docker build instructions: //p' "$MOCK_LOG" | grep -v '^$'; }
# The instructions file is in the stage of a layer, empty or not.
instructions_there() { grep -c ' build instructions file: ' "$MOCK_LOG"; }
# Stops with a refusal that gives the plugin, the file and the line.
assert_refused() {
  assert_failure
  assert_output --partial "the plugin $1: $2: $3"
  assert_output --partial "run 'oshbx plugins disable $1' to turn it off"
}
layer_plugin() {
  local name="$1"
  mkdir -p -- "$OSHBX_CFG/plugins/$name/image"
  plugins_on "$name"
  printf 'description A layer\n' >"$OSHBX_CFG/plugins/$name/plugin.conf"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/$name/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/$name/image/${name}-marker"
  printf '  %s_download:\n    name: %s\n    endpoints: []\n    binaries: []\n' "$name" "$name" \
    >"$OSHBX_CFG/plugins/$name/network.yaml"
}
# The plugin podman, which names podman as its compute driver, with docker off.
podman_plugin() {
  ready proj
  plugins_off docker
  export MOCK_GATEWAY_DRIVER=podman
  printf 'driver podman\n' | conf_plugin podman
}
# The github plugin on, with its provider in place and its profile stamped, as a setup leaves it.
github_on() {
  use_bundled plugin github
  sha256sum "$OSHBX_CFG/plugins/github/profile.yaml" >>"$OSHBX_STATE_DIR/profiles.sha256"
  touch "$OSHBX_TEST_SBOX/provider-github"
}
# The bundled plugin that starts sessions, in a plugin of the user's that brings a layer: its layer gets the
# instructions file.
harness_with_layer() {
  local name=${1:-a}
  mkdir -p -- "$OSHBX_CFG/plugins/$name/image"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/$name/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/$name/image/${name}-marker"
  trust "$name"
}

@test "plugin-api: Anatomy of a plugin (The smallest plugin): a directory with plugin.conf alone, plugin.sh, sandbox.sh, network.yaml or profile.yaml loads, and no layer is built for it" {
  local d="$BATS_TEST_TMPDIR/proj" kind
  ready proj
  for kind in conf sh network profile; do mkdir -p -- "$OSHBX_CFG/plugins/bare-$kind"; done
  printf 'description Nothing but a conf\n' >"$OSHBX_CFG/plugins/bare-conf/plugin.conf"
  printf '# shellcheck shell=bash\n' >"$OSHBX_CFG/plugins/bare-sh/plugin.sh"
  printf '  bare_network:\n    name: bare network\n    endpoints: []\n    binaries: []\n' >"$OSHBX_CFG/plugins/bare-network/network.yaml"
  printf 'id: bare\n' >"$OSHBX_CFG/plugins/bare-profile/profile.yaml"
  plugins_on bare-conf bare-sh bare-network bare-profile
  # A plugin that brings a profile, turned on after the setup: oshbx setup reads it before the rebuild.
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  run grep -c '^docker build --' "$MOCK_LOG"
  assert_success
  assert_output 1
  run grep -c 'docker build context: \(bare-conf\|bare-sh\|bare-network\|bare-profile\)' "$MOCK_LOG"
  assert_failure
  mkdir -p -- "$OSHBX_CFG/plugins/bare-image/image"
  printf 'description A layer alone\n' >"$OSHBX_CFG/plugins/bare-image/plugin.conf"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/bare-image/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/bare-image/image/bare-image-marker"
  plugins_on bare-image
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: bare-image-marker$'
}

@test "plugin-api: Anatomy of a plugin (Everything): with sandbox.sh, image/ and network.yaml, its layer is built and its rules join the policy" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/plugins/tools/image"
  cat >"$OSHBX_CFG/plugins/tools/sandbox.sh" <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_tools() { echo "tools ran" >&2; }
SANDBOX
  layer_plugin tools
  printf 'description A layer\nafter_push tools\n' >"$OSHBX_CFG/plugins/tools/plugin.conf"
  trust tools
  run oshbx "$d" rebuild
  assert_success
  run grep -c -- '--build-arg BASE=oshbx-base:' "$MOCK_LOG"
  assert_success
  assert_output 1
  assert_file_contains "$MOCK_LOG" 'docker build context: tools-marker'
  run grep -c '^  tools_download:$' "$(assembled_policy)"
  assert_success
  assert_output 1
  run oshbx "$d" push
  assert_success
  assert_output --partial 'tools ran'
}

@test "plugin-api: Anatomy of a plugin (A plugin that a profile alone doesn't make): a directory with none of the six files stops oshbx, which names them" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/plugins/notes"
  plugins_on notes
  printf '# notes\n' >"$OSHBX_CFG/plugins/notes/README.md"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin notes in $OSHBX_CFG/plugins/notes has none of plugin.conf, plugin.sh, sandbox.sh, image/,"
  assert_output --partial 'profile.yaml'
  assert_output --partial "Run 'oshbx plugins disable notes'"
}

@test "plugin-api: The conf is data (Nothing of it runs): a conf line with a command substitution stops oshbx, and nothing of it runs" {
  local d="$BATS_TEST_TMPDIR/proj" x="$BATS_TEST_TMPDIR/x"
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'copy $(touch %s) /sandbox/x\n' "$x" | conf_plugin mine
  run oshbx "$d" pull
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy $(touch'
  assert_not_exists "$x"
}

@test "plugin-api: The conf is data (A hash in a sentence): a # that doesn't start the line is a character of the instruction" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  printf 'instruct Ask in #dev before you change a build file\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build instructions: Ask in #dev before you change a build file$'
}

@test "plugin-api: The conf is data (A conf that is refused): oshbx plugins disable turns the plugin off, as oshbx reads no conf" {
  printf 'sandbox /sandbox/repo\n' | conf_plugin mine
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mine
  assert_success
  assert_file_contains "$OSHBX_CFG/config" '^plugins=$'
}

@test "plugin-api: The conf is data (A conf without a preamble): the first line is a key, and oshbx asks for no format and no version" {
  printf 'description The tools of a repository\ncache /sandbox/.cache/tools\n' | conf_plugin mine
  run oshbx "$BATS_TEST_TMPDIR" plugins wants mine
  assert_success
  assert_line 'mine: The tools of a repository'
  assert_line 'cache /sandbox/.cache/tools'
}

@test "plugin-api: The plugin file holds hooks alone (\`ls\` and \`halt\` skip it): no command that lists or turns a plugin on sources plugin.sh" {
  local marker="$BATS_TEST_TMPDIR/sourced" cmd
  write_plugin mine <<PLUGIN
touch "$marker"
PLUGIN
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  stub_harness a
  for cmd in 'ls' 'halt' 'plugins' 'plugins enable --yes opencode' 'plugins disable opencode' 'plugins harness default a' \
    'plugins wants opencode' 'help' '--version' 'completion bash'; do
    read -r -a words <<<"$cmd"
    run oshbx "$BATS_TEST_TMPDIR" "${words[@]}"
    assert_success
    assert_not_exists "$marker"
  done
}

@test "plugin-api: The plugin file holds hooks alone (A plugin without one): a plugin with a conf alone loads, and nothing of its own runs on the host" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  printf 'description Notes of the repository\npersist /sandbox/.local/share/notes\ncopy ~/.config/notes /sandbox/.config/notes config.toml\n' |
    conf_plugin mine
  mkdir -p -- "$HOME/.config/notes"
  printf 'x = 1\n' >"$HOME/.config/notes/config.toml"
  run oshbx "$d" push
  assert_success
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_line --regexp '^plugin +on +- +mine +[^ ]+ +data +trusted$'
  # The conf alone did the work: the copy came in, and the directory is one oshbx saves.
  run grep -E "^openshell sandbox upload $(sb_name "$d") \S+/copy-in/notes /sandbox/.config --no-git-ignore$" "$MOCK_LOG"
  assert_success
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/notes"
  echo hi >"$OSHBX_TEST_ROOT/.local/share/notes/a"
  run oshbx "$d" discard
  assert_success
  assert_equal hi "$(saved "$(archive_of proj /sandbox/.local/share/notes)" a)"
}

@test "plugin-api: The plugin file holds hooks alone (Every other command loads it): before anything else is done, even where the command stops at once" {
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
  for cmd in setup diagnose prune; do
    rm -f -- "$marker"
    run bash -c 'cd -- "$1" && bash "$2" "$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$cmd"
    assert_file_exists "$marker"
  done
  ready proj
  write_plugin mine <<PLUGIN
touch "$marker"
PLUGIN
  harness_binary a 'true'
  run oshbx "$BATS_TEST_TMPDIR/proj"
  assert_success
  assert_file_exists "$marker"
}

@test "plugin-api: The keys of the conf (A line that is there twice): two driver lines stop oshbx, which prints the two lines" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_off docker
  printf 'driver one\ndriver two\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'driver two'
  assert_output --partial 'driver one'
  assert_output --partial 'the key driver is there twice'
}

@test "plugin-api: The lines of a key that repeats (Several commands): two after_push lines run both, in the order of the file" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'after_push mine first\nafter_push mine second\n' | conf_plugin mine
  sandbox_of mine <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_mine() { echo "oshbx_mine $1" >&2; }
SANDBOX
  run oshbx "$d" push
  assert_success
  run grep '^oshbx_mine ' <<<"$output"
  assert_success
  assert_output $'oshbx_mine first\noshbx_mine second'
}

@test "plugin-api: A line the conf refuses (A key that isn't known): oshbx stops and names the key, the plugin, the file and the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'sandbox /sandbox/repo\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'sandbox /sandbox/repo'
  assert_output --partial "oshbx doesn't know the key sandbox"
}

@test "plugin-api: A line the conf refuses (A key alone): a key alone in a plugin.conf stops oshbx, which names the plugin, the file and the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'clean\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'clean'
  assert_output --partial 'the key clean is alone'
}

@test "plugin-api: A line the conf refuses (A mode that is not allowed): oshbx stops and prints the form mount VOLUME DIR [ro]" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'mount shared-tools /mnt/tools rw\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'mount shared-tools /mnt/tools rw'
  assert_output --partial 'mount VOLUME DIR [ro]'
  printf 'mount shared-tools\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'mount shared-tools'
  assert_output --partial 'mount VOLUME DIR [ro]'
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  printf 'mount other-tools /mnt/tools ro\n' | conf_plugin other
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two plugins mount a volume at /mnt/tools: mine and other'
}

@test "plugin-api: A line the conf refuses (A word the key doesn't take): driver docker extra stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_off docker
  printf 'driver docker extra\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'driver docker extra'
}

@test "plugin-api: A driver line (A name that is not one): oshbx stops and names the value" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_off docker
  printf 'driver Docker_Desktop\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'driver Docker_Desktop'
  assert_output --partial "not a name for a compute driver: 'Docker_Desktop'"
  printf 'driver\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'driver'
}

@test "plugin-api: A driver line (Two on): docker and podman both on stop oshbx before anything runs, which names the two" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_on docker podman
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two driver plugins are on: docker and podman'
  assert_output --partial "turn one off: run 'oshbx plugins disable NAME'"
  assert_not_called '^openshell sandbox'
}

@test "plugin-api: Values the conf expands (A directory that moved): a variable with a default picks the directory, and a ~ at the start of either is the home directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'copy ${MINE_DIR:-~/.config/mine} /sandbox/.config/mine\n' | conf_plugin mine
  mkdir -p -- "$HOME/.config/mine" "$HOME/elsewhere/mine"
  printf 'default\n' >"$HOME/.config/mine/a.toml"
  printf 'moved\n' >"$HOME/elsewhere/mine/a.toml"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.config/mine/a.toml" '^default$'
  rm -rf -- "$OSHBX_TEST_ROOT/.config"
  export MINE_DIR="$HOME/elsewhere/mine"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.config/mine/a.toml" '^moved$'
}

@test "plugin-api: Values the conf expands (A blank where a path is): a variable that isn't set makes the value empty, and oshbx stops and prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'persist $MISSING/tools\n' | conf_plugin mine
  run oshbx "$d" pull
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist $MISSING/tools'
  assert_output --partial 'a persist line names a directory below /sandbox'
}

@test "plugin-api: Values the conf expands (An apostrophe): a quote is a character of the instruction" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  printf "instruct Don't guess a version; ask.\n" | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker build instructions: Don't guess a version; ask.$"
}

@test "plugin-api: Values the conf expands (A literal dollar): two dollars are one" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'instruct A call costs $$5\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_file_contains "$MOCK_LOG" '^docker build instructions: A call costs $5$'
}

@test "plugin-api: Values the conf expands (A value in quotes): oshbx stops and says that a value isn't quoted" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy "~/.config/mine" /sandbox/mine\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy "~/.config/mine" /sandbox/mine'
  assert_output --partial "a value isn't quoted"
}

@test "plugin-api: Commands in the sandbox (The tools of a repository): after_push mise \$TARGET runs oshbx_mise /sandbox/repo after the upload of the push" {
  local d="$BATS_TEST_TMPDIR/proj" n
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'after_push mise $TARGET\n' | conf_plugin mise
  sandbox_of mise <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_mise() { echo "oshbx_mise $1" >&2; }
SANDBOX
  n="$(sb_name "$d")"
  run oshbx "$d" push
  assert_success
  assert_output --regexp 'oshbx_mise .*sandbox/proj'
  run grep -n "^openshell sandbox upload $n .*upload/proj /sandbox " "$MOCK_LOG"
  assert_success
  upload_at=${output%%:*}
  run grep -n "^openshell sandbox exec --no-login-shell $n -- sh -c <text> oshbx mise " "$MOCK_LOG"
  assert_success
  ((upload_at < ${output%%:*}))
}

@test "plugin-api: Commands in the sandbox (A function of another plugin): a clean line that names the function of another plugin stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'clean opencode_clean\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'clean opencode_clean'
  assert_output --partial "not a function of mine: 'opencode_clean'"
}

@test "plugin-api: Commands in the sandbox (A name that starts like the plugin): open and opencode are two plugins, and the line is refused" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'clean opencode_clean\n' | conf_plugin open
  run oshbx "$d" pull
  assert_refused open "$OSHBX_CFG/plugins/open/plugin.conf" 'clean opencode_clean'
}

@test "plugin-api: Commands in the sandbox (Without the function): oshbx stops and names the plugin and the function" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'clean mine\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'clean mine'
  assert_output --partial 'the sandbox files of mine define no function oshbx_mine'
  sandbox_of mine <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_mine_other() { :; }
SANDBOX
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'clean mine'
  assert_output --partial 'the sandbox files of mine define no function oshbx_mine'
}

@test "plugin-api: A command of the conf that fails (The tools don't install): oshbx warns, prints what the sandbox said, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'after_push mise\n' | conf_plugin mise
  sandbox_of mise <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_mise() { echo "mise: cannot install" >&2; return 1; }
SANDBOX
  run oshbx "$d" push
  assert_success
  assert_output --partial 'mise: cannot install'
  assert_output --partial 'WARNING: the after_push line mise of mise failed in the sandbox; the push goes on'
  assert_output --partial 'pushed:'
}

@test "plugin-api: A command of the conf that fails (The removal fails): the push stops, nothing is copied into its place, and the error names the plugin to disable" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'clean claude_clean\ncopy ~/.claude /sandbox/.claude\n' | conf_plugin claude
  sandbox_of claude <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_claude_clean() { echo "claude_clean: cannot remove" >&2; return 1; }
SANDBOX
  printf 'x\n' >"$HOME/.claude.md"
  mkdir -p -- "$HOME/.claude"
  printf 'x\n' >"$HOME/.claude/CLAUDE.md"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'claude_clean: cannot remove'
  assert_output --partial "run the command again, or 'oshbx plugins disable claude'"
  assert_not_called 'openshell sandbox upload .*copy-in'
  assert_not_exists "$OSHBX_TEST_ROOT/.claude"
}

@test "plugin-api: A copy of the host (Two entries): the entries named are in the sandbox, and nothing else of that directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~/.config/mine /sandbox/.config a.toml b.toml\n' | conf_plugin mine
  mkdir -p -- "$HOME/.config/mine/sub"
  printf 'a\n' >"$HOME/.config/mine/a.toml"
  printf 'b\n' >"$HOME/.config/mine/b.toml"
  printf 'c\n' >"$HOME/.config/mine/c.toml"
  printf 's\n' >"$HOME/.config/mine/sub/s"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.config/a.toml" '^a$'
  assert_file_contains "$OSHBX_TEST_ROOT/.config/b.toml" '^b$'
  assert_not_exists "$OSHBX_TEST_ROOT/.config/c.toml"
  assert_not_exists "$OSHBX_TEST_ROOT/.config/sub"
}

@test "plugin-api: A copy of the host (The whole directory): every entry of the host directory is under the sandbox directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~/.agents/skills /sandbox/.agents/skills\n' | conf_plugin mine
  mkdir -p -- "$HOME/.agents/skills/one"
  printf '# one\n' >"$HOME/.agents/skills/one/SKILL.md"
  printf '# two\n' >"$HOME/.agents/skills/two.md"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.agents/skills/one/SKILL.md" '^# one$'
  assert_file_contains "$OSHBX_TEST_ROOT/.agents/skills/two.md" '^# two$'
}

@test "plugin-api: A copy of the host (A directory into the one of its name): the directory of the host lands under its name in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~/.codex /sandbox/.local/share/codex\n' | conf_plugin mine
  mkdir -p -- "$HOME/.codex"
  printf 'model = "x"\n' >"$HOME/.codex/config.toml"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.local/share/codex/config.toml" '^model = "x"$'
}

@test "plugin-api: A copy of the host (Without the directory): oshbx warns that the sandbox runs without it, and the push goes on" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~/.config/mine /sandbox/.config/mine\n' | conf_plugin mine
  run oshbx "$d" push
  assert_success
  assert_output --partial "WARNING: no $HOME/.config/mine on the host, so the sandbox runs without it"
  assert_output --partial 'pushed:'
}

@test "plugin-api: What a copy may read (The home directory): copy ~ stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~ /sandbox/home\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~ /sandbox/home'
  assert_output --partial "a copy may read a directory below the home directory alone: $HOME resolves to $HOME"
}

@test "plugin-api: What a copy may read (A secret store): copy ~/.ssh stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy ~/.ssh /sandbox/.ssh\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~/.ssh /sandbox/.ssh'
  assert_output --partial "a copy may not read $HOME/.ssh,"
}

@test "plugin-api: What a copy may read (A directory outside the home): copy /etc stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'copy /etc /sandbox/etc\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy /etc /sandbox/etc'
  assert_output --partial 'a copy may read a directory below the home directory alone'
}

@test "plugin-api: What a copy may read (A directory that contains one): the configuration folder of the user contains one oshbx refuses" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'copy ${XDG_CONFIG_HOME:-$HOME/.config} /sandbox/.config\n' | conf_plugin mine
  run oshbx "$d" pull
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ${XDG_CONFIG_HOME:-$HOME/.config} /sandbox/.config'
  assert_output --partial 'nor a directory that contains it'
}

@test "plugin-api: What a copy may read (A link to a secret store): the link is followed before the check, and the line is refused" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config" "$HOME/.ssh"
  ln -s -- "$HOME/.ssh" "$HOME/.config/mine"
  printf 'copy ~/.config/mine /sandbox/mine\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~/.config/mine /sandbox/mine'
  assert_output --partial "a copy may not read $HOME/.ssh, nor a directory that contains it: $HOME/.config/mine resolves to $HOME/.ssh"
}

@test "plugin-api: What a copy may read (A link to a secret store): a file whose link has a relative target in the secret store is refused, with the path as resolved" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config/mine" "$HOME/.ssh"
  : >"$HOME/.ssh/key"
  ln -s -- ../../.ssh/key "$HOME/.config/mine/key"
  printf 'copy ~/.config/mine/key /sandbox/key\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~/.config/mine/key /sandbox/key'
  assert_output --partial "resolves to $HOME/.ssh/key"
}

@test "plugin-api: What a copy may read (The configuration of OpenShell): a conf that copies the folder of OpenShell is refused, wherever XDG_CONFIG_HOME points" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # shellcheck disable=SC2016  # a conf line keeps its $
  printf 'copy ${XDG_CONFIG_HOME:-$HOME/.config}/openshell /sandbox/openshell\n' | conf_plugin mine
  run oshbx "$d" pull
  # shellcheck disable=SC2016  # a conf line keeps its $
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ${XDG_CONFIG_HOME:-$HOME/.config}/openshell /sandbox/openshell'
  assert_output --partial "a copy may not read $XDG_CONFIG_HOME/openshell"
}

@test "plugin-api: What a copy may read (What the refusal names): the line, the source as resolved, the drop-in and the way to turn the plugin off" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'description Nothing\n' | conf_plugin mine
  write_drop_in mine 10-copy.conf <<'CONF'
copy ~/.ssh /sandbox/.ssh
CONF
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine.d/10-copy.conf" 'copy ~/.ssh /sandbox/.ssh'
  assert_output --partial "resolves to $HOME/.ssh"
  assert_output --partial '10-copy.conf'
}

@test "plugin-api: A credential file (A file that gives the credential): credential VAR PATH gives the provider the line of the file, and no credential plugin is asked for it" {
  local d="$BATS_TEST_TMPDIR/proj"
  credentialed
  mkdir -p -- "$HOME/.config/mine"
  printf 'from-the-file\n' >"$HOME/.config/mine/key"
  write_plugin mine <<'PLUGIN'
mine_credential() { echo "the hook ran" >>"$MOCK_LOG"; cat "$KEY"; }
PLUGIN
  printf 'credential A_KEY ~/.config/mine/key\n' >"$OSHBX_CFG/plugins/mine/plugin.conf"
  trust mine
  export MOCK_PROFILES=known
  forget_calls
  run oshbx "$d" setup
  assert_success
  assert_file_contains "$MOCK_LOG" '^  A_KEY=from-the-file$'
  run grep 'the hook ran' "$MOCK_LOG"
  assert_failure
}

@test "plugin-api: A credential file (A secret store): a credential line that names a file under ~/.ssh stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.ssh"
  : >"$HOME/.ssh/key"
  printf 'credential A_KEY ~/.ssh/key\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'credential A_KEY ~/.ssh/key'
}

@test "plugin-api: A credential file (A secret store): a file reached through a link to the secret store stops oshbx, which names the path as resolved" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config" "$HOME/.ssh"
  : >"$HOME/.ssh/key"
  ln -s -- "$HOME/.ssh" "$HOME/.config/mine"
  printf 'credential A_KEY ~/.config/mine/key\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'credential A_KEY ~/.config/mine/key'
  assert_output --partial "a credential may not read $HOME/.ssh, nor a directory that contains it: $HOME/.config/mine/key resolves to $HOME/.ssh/key"
}

@test "plugin-api: A credential file (A link to a file outside the home): the link is followed before the check, and the line is refused" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config/mine"
  ln -s -- /etc/profile "$HOME/.config/mine/key"
  printf 'credential A_KEY ~/.config/mine/key\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'credential A_KEY ~/.config/mine/key'
  assert_output --partial "resolves to $(cd -P /etc && pwd -P)/profile"
}

@test "plugin-api: A credential file (A link to a file outside the home): a link with a relative target is followed before the check too, and the line is refused" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  # $HOME is $BATS_TEST_TMPDIR/home.
  mkdir -p -- "$HOME/.config/mine" "$BATS_TEST_TMPDIR/outside"
  : >"$BATS_TEST_TMPDIR/outside/profile"
  ln -s -- ../../../outside/profile "$HOME/.config/mine/key"
  printf 'credential A_KEY ~/.config/mine/key\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'credential A_KEY ~/.config/mine/key'
  assert_output --partial "resolves to $BATS_TEST_TMPDIR/outside/profile"
}

@test "plugin-api: A credential file (A directory): a credential line that names a directory stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config/mine"
  printf 'credential A_KEY ~/.config/mine\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'credential A_KEY ~/.config/mine'
}

@test "plugin-api: A path of the conf (A parent directory): a path with .. stops oshbx before anything runs, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'persist /sandbox/../etc\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist /sandbox/../etc'
  assert_not_called '^openshell sandbox'
  printf 'persist /sandbox//etc\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist /sandbox//etc'
  printf 'persist /sandbox/etc/\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist /sandbox/etc/'
  printf 'persist /sandbox\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist /sandbox'
}

@test "plugin-api: A path of the conf (An entry that climbs): an entry with a slash, a dot or two stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$HOME/.config/mine"
  printf 'copy ~/.config/mine /sandbox/mine ../../.ssh\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~/.config/mine /sandbox/mine ../../.ssh'
  printf 'copy ~/.config/mine /sandbox/mine sub/file\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'copy ~/.config/mine /sandbox/mine sub/file'
}

@test "plugin-api: Directories that overlap (One in another): two plugins that keep a directory in another stop oshbx, which prints the two lines" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'persist /sandbox/.local/share\n' | conf_plugin mine
  printf 'persist /sandbox/.local/share/codex\n' | conf_plugin other
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the plugins mine and other keep directories that overlap:'
  assert_output --partial 'plugins/other/plugin.conf: persist /sandbox/.local/share/codex'
  printf 'cache /sandbox/.local/share/codex\n' | conf_plugin other
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cache /sandbox/.local/share/codex'
  printf 'persist /sandbox/.local/share/tools\n' | conf_plugin mine
  printf 'persist /sandbox/.local/share/tools\n' | conf_plugin other
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'two plugins keep /sandbox/.local/share/tools: mine and other'
}

@test "plugin-api: Directories that overlap (Over a mounted volume): a directory oshbx keeps under a mount stops oshbx, which prints the two lines" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'persist /sandbox/tools\n' | conf_plugin mine
  printf 'mount vol /sandbox/tools\n' | conf_plugin other
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the plugin mine keeps a directory that overlaps the mount of other:'
  assert_output --partial 'persist /sandbox/tools'
  assert_output --partial 'mount vol /sandbox/tools'
}

@test "plugin-api: A diagnose URL (The link is up): its output has ok docker-mcp, and this check isn't what makes it fail" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin docker-mcp
  use_bundled plugin pass
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  curl_stub
  run oshbx "$d" diagnose
  assert_success
  assert_line --regexp '^ok +docker-mcp$'
  assert_file_contains "$MOCK_LOG" '^curl -fsS -o /dev/null --max-time 5 http://127.0.0.1:8811/health$'
}

@test "plugin-api: A diagnose URL (The link is down): its output has FAIL docker-mcp: and the remedy, and its exit status is 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin docker-mcp
  use_bundled plugin pass
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  curl_stub
  export MOCK_CURL_FAIL=1
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line --regexp '^FAIL +docker-mcp: nothing answers on port 8811 of the host: run the gateway as the README says, bound to 127.0.0.1 or to every interface, since one bound to docker0 alone answers the sandbox and not oshbx;'
  assert_line 'a check failed: fix it, then run oshbx diagnose again'
}

@test "plugin-api: A diagnose URL (An address on the internet): oshbx stops before anything runs and prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'diagnose https://example.com/health\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'diagnose https://example.com/health'
  assert_not_called '^openshell sandbox'
  printf 'diagnose ftp://127.0.0.1/x\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'diagnose ftp://127.0.0.1/x'
  printf 'diagnose http://192.168.1.2:8811/health\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_success
  printf 'diagnose http://[::1]:8811/health\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_success
}

@test "plugin-api: A harness registers its command (A command with arguments): oshbx <harness> runs it with its arguments" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  plugins_off a
  printf 'harness a --sandbox --verbose\n' | conf_plugin a
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'printf "%s" "$*" >"$OSHBX_TEST_ROOT/args"'
  run oshbx "$d" a
  assert_success
  assert_equal '--sandbox --verbose' "$(cat "$OSHBX_TEST_ROOT/args")"
}

@test "plugin-api: A harness registers its command (No command): a conf that holds harness alone stops oshbx, which names the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'harness\n' | conf_plugin mute
  run oshbx "$d" pull
  assert_refused mute "$OSHBX_CFG/plugins/mute/plugin.conf" 'harness'
  assert_output --partial 'the key harness is alone: write its value'
}

@test "plugin-api: A drop-in directory (A file that is no drop-in): oshbx stops before anything runs, names the file and the form of a drop-in" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp README.md <<'NOTE'
Notes of mine.
NOTE
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin docker-mcp: $OSHBX_CFG/plugins/docker-mcp.d/README.md is no drop-in"
  assert_output --partial 'a drop-in is a regular file that ends in .conf, .sh, .yaml or .plugin.sh, a directory image,'
  assert_output --partial 'or a profile.yaml'
}

@test "plugin-api: A drop-in directory (A plugin that is off): nothing of the drop-ins of a plugin that is off is read, and no warning comes" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_drop_in mise 10-mine.conf <<'CONF'
sandbox /sandbox/repo
CONF
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  run grep 'mise\.d' <<<"$output"
  assert_failure
}

@test "plugin-api: A drop-in directory (A name that starts with a dot): a name that starts with . or #, or ends with ~, is nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp .DS_store <<'X'
junk
X
  write_drop_in docker-mcp '#20-mine.conf' <<'X'
sandbox /sandbox/repo
X
  write_drop_in docker-mcp '20-mine.conf~' <<'X'
sandbox /sandbox/repo
X
  write_drop_in docker-mcp 30-real.conf <<'CONF'
instruct A real drop-in.
CONF
  run oshbx "$d" pull
  assert_success
}

@test "plugin-api: A drop-in directory (A directory in it): an image/ directory in it builds as a layer right after the layer of the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  use_bundled plugin docker-mcp
  : >"$OSHBX_CFG/plugins/docker-mcp/image/docker-mcp-marker"
  mkdir -p -- "$OSHBX_CFG/plugins/docker-mcp.d/image"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/plugins/docker-mcp.d/image/Dockerfile"
  : >"$OSHBX_CFG/plugins/docker-mcp.d/image/docker-mcp.d-marker"
  # Trusted again, as its user agrees.
  trust docker-mcp
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build context: .*-marker$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: a-marker\ndocker build context: docker-mcp-marker\ndocker build context: docker-mcp.d-marker')"
}

@test "plugin-api: A drop-in directory (Another directory in it): a directory in it other than image stops oshbx, which names it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker-mcp
  mkdir -p -- "$OSHBX_CFG/plugins/docker-mcp.d/layers"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin docker-mcp: $OSHBX_CFG/plugins/docker-mcp.d/layers is no drop-in"
}

@test "plugin-api: A drop-in directory that names no plugin (A name that is no plugin): oshbx warns once, naming the directory and the fix, and the overview says it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_drop_in docker-mc 10-mine.conf <<'CONF'
instruct Nothing.
CONF
  run oshbx "$d" pull
  assert_success
  assert_line --regexp '^WARNING: plugins/docker-mc\.d names no plugin: rename it to <plugin>\.d or remove it$'
  assert_success
  run grep -c 'names no plugin' <<<"$output"
  assert_success
  assert_output 1
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp "docker-mc\.d names no plugin: rename it to <plugin>\.d or remove it"
  run grep -c 'docker-mc\.d' <<<"$output"
  assert_success
  assert_output 1
}

@test "plugin-api: A conf drop-in (A line added): a line of a drop-in counts as the plugin's own, after the lines of its conf" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp 20-notes.conf <<'CONF'
instruct Keep notes under /sandbox/notes
CONF
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  assert_equal "## docker-mcp
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.
Keep notes under /sandbox/notes" "$(instructions)"
}

@test "plugin-api: A conf drop-in (A key reset): a mount alone in a drop-in makes the plugin mount no volume" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp 10-no-mount.conf <<'CONF'
mount
CONF
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  assert_not_called 'openshell sandbox create .*docker-mcp-downloads'
}

@test "plugin-api: A conf drop-in (A key that says what the plugin is): a harness line in a drop-in stops oshbx, which names the plugin, the drop-in and the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin mise
  write_drop_in mise 10-mine.conf <<'CONF'
harness mine
CONF
  run oshbx "$d" pull
  assert_refused mise "$OSHBX_CFG/plugins/mise.d/10-mine.conf" 'harness mine'
  assert_output --partial 'a harness is a plugin of its own'
}

@test "plugin-api: A conf drop-in (The network rules reset): network alone in a drop-in drops the rules of the plugin, and the *.yaml drop-ins remain" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  use_bundled plugin mise
  write_drop_in mise 10-reset.conf <<'CONF'
network
CONF
  write_drop_in mise 20-mine.yaml <<'YAML'
  mise_of_mine:
    name: The one host mine needs
    endpoints:
      - host: mise.example
    binaries: []
YAML
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$(assembled_policy)" '^  mise_of_mine:$'
  run grep '^  mise_tools:$' "$(assembled_policy)"
  assert_failure
}

@test "plugin-api: A conf drop-in (The order of the drop-ins): the lines of 10-a.conf come before those of 20-b.conf" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp 20-b.conf <<'CONF'
instruct B comes second.
CONF
  write_drop_in docker-mcp 10-a.conf <<'CONF'
instruct A comes first.
CONF
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  assert_equal "## docker-mcp
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.
A comes first.
B comes second." "$(instructions)"
}

@test "plugin-api: A drop-in can't take away what runs (A key that runs something): clean alone in a drop-in stops oshbx, which says to write the clean line to run instead" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin claude
  write_drop_in claude 10-no-clean.conf <<'CONF'
clean
CONF
  run oshbx "$d" pull
  assert_refused claude "$OSHBX_CFG/plugins/claude.d/10-no-clean.conf" 'clean'
  assert_output --partial "a drop-in can't take away what runs: write the clean line to run instead"
}

@test "plugin-api: A sandbox drop-in (A function added): a function of a *.sh drop-in runs in the sandbox, after the function of the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin mise
  write_drop_in mise 20-extra.sh <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_mise_extra() { echo "oshbx_mise_extra ran with $1"; }
SANDBOX
  # FN is mise_extra: the name of the plugin, _ and more. The words after it are its arguments.
  write_drop_in mise 10-extra.conf <<'CONF'
after_push mise_extra $TARGET
CONF
  run oshbx "$d" push
  assert_success
  assert_output --regexp 'oshbx_mise_extra ran with .*sandbox/proj'
  run grep -n -E '^openshell sandbox exec --no-login-shell \S+ -- sh -c <text> oshbx mise ' "$MOCK_LOG"
  assert_success
  first=${output%%:*}
  run grep -n -E '^openshell sandbox exec --no-login-shell \S+ -- sh -c <text> oshbx mise_extra ' "$MOCK_LOG"
  assert_success
  ((first < ${output%%:*}))
}

@test "plugin-api: A sandbox drop-in (A function replaced): a function a *.sh drop-in defines again runs in place of the plugin's" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin claude
  write_drop_in claude 30-mine.sh <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_claude_clean() { echo "the clean-up of the drop-in ran"; }
SANDBOX
  run oshbx "$d" push
  assert_success
  assert_output --partial 'the clean-up of the drop-in ran'
  assert_not_exists "$OSHBX_TEST_ROOT/.local/share/claude"
}

@test "plugin-api: A sandbox drop-in (A drop-in that doesn't parse): a syntax error stops oshbx, which names the plugin, the drop-in and what sh said" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin claude
  write_drop_in claude 20-mine.sh <<'SANDBOX'
#!/bin/sh
oshbx_claude_clean() { echo "unterminated
SANDBOX
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin claude: the drop-in $OSHBX_CFG/plugins/claude.d/20-mine.sh doesn't parse:"
  assert_output --partial "$(sh -n "$OSHBX_CFG/plugins/claude.d/20-mine.sh" 2>&1)"
  assert_output --partial "run 'oshbx plugins disable claude' to turn it off"
  assert_not_called '^openshell sandbox '
}

@test "plugin-api: A host drop-in (A hook added): a hook that a *.plugin.sh drop-in defines runs before every session, after the hook of the plugin before it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  use_bundled plugin docker-mcp
  write_drop_in docker 20-note.plugin.sh <<'HOOK'
docker_session_pre() { echo "hook of $OSHBX_PLUGIN in $OSHBX_PLUGIN_DIR" >>"$MOCK_LOG"; }
HOOK
  write_drop_in docker-mcp 30-token.plugin.sh <<'HOOK'
docker_mcp_session_pre() { echo "hook of $OSHBX_PLUGIN in $OSHBX_PLUGIN_DIR" >>"$MOCK_LOG"; }
HOOK
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  forget_calls
  run oshbx "$d"
  assert_success
  run grep '^hook of ' "$MOCK_LOG"
  assert_output "hook of docker in $OSHBX_CFG/plugins/docker
hook of docker-mcp in $OSHBX_CFG/plugins/docker-mcp"
}

@test "plugin-api: A host drop-in (A drop-in that doesn't parse): a syntax error stops oshbx before anything runs, which names the plugin, the drop-in and what bash said" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker
  write_drop_in docker 20-mine.plugin.sh <<'HOOK'
docker_diagnose() { echo "unterminated
HOOK
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin docker: the drop-in $OSHBX_CFG/plugins/docker.d/20-mine.plugin.sh doesn't parse:"
  assert_output --partial "$(bash -n "$OSHBX_CFG/plugins/docker.d/20-mine.plugin.sh" 2>&1)"
  assert_output --partial "run 'oshbx plugins disable docker' to turn it off"
  assert_not_called '^openshell sandbox '
}

@test "plugin-api: A profile drop-in (A profile replaced): the profile.yaml of the drop-in directory is the profile of the plugin, and the wants name it without every tool" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker-mcp
  write_drop_in docker-mcp profile.yaml <<'YAML'
id: mcp-gateway
env_vars: [MINE_TOKEN]
YAML
  run oshbx "$BATS_TEST_TMPDIR" plugins wants docker-mcp
  assert_success
  assert_output --partial 'profile.yaml: profile mcp-gateway'
  refute_output --partial 'mcp: every tool'
}

@test "plugin-api: A profile drop-in (A profile given): a plugin without a profile.yaml gets the one of its drop-in directory" {
  write_plugin mine </dev/null
  write_drop_in mine profile.yaml <<'YAML'
id: mine
env_vars: [MINE_KEY]
YAML
  write_plugin pass <<'PLUGIN'
pass_credential() { echo from-pass; }
PLUGIN
  export MOCK_PROFILES=import
  run oshbx "$BATS_TEST_TMPDIR" setup
  assert_success
  assert_output --partial '==> profile import: mine'
  assert_file_contains "$MOCK_LOG" '^  MINE_KEY=from-pass$'
  run oshbx "$BATS_TEST_TMPDIR" plugins wants mine
  assert_output --partial 'profile.yaml: profile mine'
}

@test "plugin-api: Instruction lines (A plugin with a line): the file holds the heading of the plugin and its line under it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  use_bundled plugin docker-mcp
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  assert_equal "## docker-mcp
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout." "$(instructions)"
}

@test "plugin-api: Instruction lines (No line): with no instruct line the file is there and holds nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_with_layer
  run oshbx "$d" rebuild
  assert_success
  assert_equal "" "$(instructions)"
  assert_file_contains "$MOCK_LOG" '^docker build instructions file: 0 lines$'
}

@test "plugin-api: Instruction lines (The order of the lines): the lines come in load order, each under the heading of its plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  plugins_on opencode
  use_bundled plugin docker-mcp
  printf 'description A plugin of mine\ninstruct Mine comes last.\n' | conf_plugin mine
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  run oshbx "$d" rebuild
  assert_success
  assert_equal "## docker-mcp
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.
## mine
Mine comes last." "$(instructions)"
}

@test "plugin-api: Instruction lines (Three quotes): a text with three quotes stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf "instruct Use ''' there\n" | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" "instruct Use ''' there"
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

@test "plugin-api: Hooks run in name order (One from the configuration folder): the clean lines run opencode, skills, claude, and the layers stack that way" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_on opencode skills
  use_bundled plugin claude
  oshbx "$BATS_TEST_TMPDIR" plugins harness default opencode
  run oshbx "$d" push
  assert_success
  assert_equal 'oshbx opencode_clean
oshbx skills_clean
oshbx claude_clean' "$(grep -o -E 'oshbx (opencode_clean|skills_clean|claude_clean)' "$MOCK_LOG")"
  run oshbx "$d" rebuild
  assert_success
  # skills brings no layer: the two that bring one stack in the same order.
  assert_equal 'image build: layer opencode
image build: layer claude' "$(grep -o -E 'image build: layer (opencode|skills|claude)' <<<"$output")"
}

@test "plugin-api: Hooks run in name order (A hook after a copy): the push_post hook of a plugin of the configuration folder runs after the copy line of claude" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_on claude
  mkdir -p -- "$HOME/.claude"
  printf '# rules\n' >"$HOME/.claude/CLAUDE.md"
  write_plugin mine <<'PLUGIN'
mine_push_post() { echo "the hook of mine ran" >>"$MOCK_LOG"; }
PLUGIN
  run oshbx "$d" push
  assert_success
  run grep -n -E 'openshell sandbox upload [^ ]+ [^ ]+/copy-in/claude /sandbox/\.local/share |the hook of mine ran' "$MOCK_LOG"
  assert_success
  assert_equal 2 "${#lines[@]}"
  [[ "${lines[0]}" == *'openshell sandbox upload'* && "${lines[1]}" == *'the hook of mine ran' ]]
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
  assert_output --partial 'ERROR: the push_post hook of mine failed'
  refute_output --partial 'a later hook ran'
  refute_output --partial 'pushed:'
  write_plugin mine <<'PLUGIN'
mine_push_post() { echo "WARNING: not mine today" >&2; return 0; }
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_output --partial 'pushed:'
}

@test "plugin-api: A failing hook ends the command (A hook that fails names its plugin): the output of oshbx diagnose ends with an error that names docker and diagnose" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker
  cat >>"$OSHBX_CFG/plugins/docker/plugin.sh" <<'PLUGIN'
docker_diagnose() { return 1; }
PLUGIN
  trust docker
  run oshbx "$d" diagnose
  assert_failure
  assert_equal "ERROR: the diagnose hook of docker failed" "${lines[-1]}"
}

@test "plugin-api: A failing hook ends the command (A hook that fails names its plugin): every hook kind ends the command with the plugin and the hook" {
  local hook d
  export MOCK_PROFILES=import
  for hook in session_pre push_clean push_post push_all_post setup_pre setup_post image_built diagnose; do
    d="$BATS_TEST_TMPDIR/proj-$hook"
    ready "proj-$hook" a
    harness_binary a 'true'
    write_plugin mine <<PLUGIN
mine_${hook}() { return 1; }
PLUGIN
    case "$hook" in
    session_pre) run oshbx "$d" ;;
    # rebuild builds the image again, so image_built runs.
    image_built) run oshbx "$d" rebuild ;;
    setup_pre | setup_post) run oshbx "$d" setup ;;
    diagnose) run oshbx "$d" diagnose ;;
    *) run oshbx "$d" push ;;
    esac
    assert_failure
    assert_line "ERROR: the ${hook} hook of mine failed"
  done
}

@test "plugin-api: The image check hook (One call per build): image_built runs once on the final image, whatever the number of layers" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  layer_plugin one
  layer_plugin two
  printf '# shellcheck shell=bash\ntwo_image_built() { log "two checked"; }\n' >"$OSHBX_CFG/plugins/two/plugin.sh"
  trust two
  run oshbx "$d" rebuild
  assert_success
  assert_equal 1 "$(grep -c '^==> two checked' <<<"$output")"
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox git --version$'
}

@test "plugin-api: The image check hook (A check of a conf): check_image gh makes oshbx run gh --version in the final image, with no network" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  github_on
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox gh --version$'
}

@test "plugin-api: The image check hook (A check that fails): when the image doesn't run gh, oshbx stops and names github" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  github_on
  export MOCK_IMAGE_VERIFY_FAIL=gh
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'gh --version does not run in oshbx-sandbox, with no network'
  assert_output --partial 'github'
}

@test "plugin-api: The diagnose hook (A plugin's link fails): a hook that prints FAIL makes oshbx diagnose end with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  configured proj
  write_plugin mine <<'PLUGIN'
mine_diagnose() { echo "ok    something"; echo "FAIL  its tool: install it"; DIAG_FAILED=1; }
PLUGIN
  run oshbx "$d" diagnose
  assert_equal 1 "$status"
  assert_line 'ok    something'
  assert_line 'FAIL  its tool: install it'
  assert_line 'a check failed: fix it, then run oshbx diagnose again'
}

@test "plugin-api: Helpers (A message for the user): log prints ==> tools installed, and work_dir, sx and cp_follow serve a hook" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() {
  log "tools installed"
  work_dir
  sx -- echo "sx ran"
  cp_follow "$OSHBX_CFG/plugins" mine "$WORK/staged"
  log "staged $(ls "$WORK/staged/mine")"
}
PLUGIN
  run oshbx "$d" push
  assert_success
  assert_line '==> tools installed'
  assert_output --partial 'sx ran'
  assert_output --partial '==> staged plugin.sh'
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
  harness_binary a 'true'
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

@test "plugin-api: No isolation between plugins (The bundled ones with a plugin.sh): docker, keychain-macos, openspec, pass, podman and secret-service-linux have one, and no other" {
  local code
  code="$(find "$ROOT/plugins" -mindepth 2 -maxdepth 2 -name plugin.sh | sed 's#/[^/]*$##; s#.*/##' | LC_ALL=C sort)"
  assert_equal 'docker
keychain-macos
openspec
pass
podman
secret-service-linux' "$code"
}

@test "plugin-api: A named compute driver (A driver without a name): driver alone stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  plugins_off docker
  printf 'driver\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'driver'
}

@test "plugin-api: A named compute driver (A plugin without hooks): a session builds the image chain, prepares the volumes and prunes images through that command" {
  local d="$BATS_TEST_TMPDIR/proj"
  podman_plugin
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin tools
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^podman build --label oshbx.inputs='
  assert_file_contains "$MOCK_LOG" '^podman volume create '
  assert_file_contains "$MOCK_LOG" '^podman image ls oshbx-base --format {{.Tag}}$'
  assert_not_called '^docker '
}

@test "plugin-api: A named compute driver (The key of the driver configuration): the driver configuration oshbx passes is keyed by that name" {
  local d="$BATS_TEST_TMPDIR/proj"
  podman_plugin
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin tools
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create .*--driver-config-json \\{\"podman\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"shared-tools\","
  run grep -c -- '--driver-config-json {"docker"' "$MOCK_LOG"
  assert_failure
}

@test "plugin-api: A named compute driver (A hook of the plugin replaces one): that hook runs in place of the one oshbx provides" {
  local d="$BATS_TEST_TMPDIR/proj"
  podman_plugin
  cat >"$OSHBX_CFG/plugins/podman/plugin.sh" <<'PLUGIN'
podman_driver_preflight() { log "the preflight of podman"; }
podman_driver_volumes_prepare() { log "the volumes of podman"; }
PLUGIN
  trust podman
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial '==> the preflight of podman'
  assert_output --partial '==> the volumes of podman'
  assert_file_contains "$MOCK_LOG" '^podman build '
}

@test "plugin-api: Groups (A harness the user wrote): oshbx plugins lists codex under harness, and oshbx codex starts a session of it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  printf 'harness codex\n' | conf_plugin codex
  harness_binary codex 'true'
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^harness +on +auto +codex '
  run oshbx "$d" codex
  assert_success
  run grep "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- codex$" "$MOCK_LOG"
  assert_success
}

@test "plugin-api: Groups (A credential plugin the user wrote): oshbx plugins lists vault under credential, and it can be the default" {
  write_plugin vault <<'PLUGIN'
vault_credential() { echo from-vault; }
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^credential +on +auto +vault '
  run oshbx "$BATS_TEST_TMPDIR" plugins credential default vault
  assert_success
  assert_output '==> the default credential is vault'
  assert_file_contains "$OSHBX_CFG/config" '^credential=vault$'
}

@test "plugin-api: Groups (Defined with the word function): a plugin whose plugin.sh defines the function after the word function is a credential plugin" {
  write_plugin vault <<'PLUGIN'
function vault_credential() {
  echo from-vault
}
PLUGIN
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_success
  assert_line --regexp '^credential +on +auto +vault '
}

@test "plugin-api: Removals come before installs (Two harnesses, one path): what one harness removes in its clean line, another installs afterwards in its hook" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  stub_harness a a
  stub_harness b b
  mkdir -p -- "$HOME/.config/b"
  printf 'c\n' >"$HOME/.config/b/c"
  printf 'clean a\n' | write_conf a
  cat >"$OSHBX_CFG/plugins/a/sandbox.sh" <<'SANDBOX'
#!/bin/sh
# shellcheck shell=sh
oshbx_a() { rm -rf -- /sandbox/x; }
SANDBOX
  printf 'copy ~/.config/b /sandbox/x\n' | write_conf b
  trust a
  trust b
  run oshbx "$d" push
  assert_success
  assert_file_exists "$OSHBX_TEST_ROOT/x/c"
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
  trust tools
  run oshbx "$d" push
  assert_success
  assert_output --partial "oshbx_tools got $OSHBX_TEST_ROOT/repo,"
  assert_output --partial 'errexit on'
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

@test "plugin-api: session_pre runs for the chosen harness alone (The hook of the other harness): the hook of the other harness does not run, those of every other plugin do" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  stub_harness a a
  stub_harness b b
  harness_binary a 'true'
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
  assert_equal 1 "$(grep -c '^==> all pushed (' <<<"$out")"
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

@test "plugin-api: Variables a hook reads (The chosen harness): HARNESS is the harness of the session, and CMD is session" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  stub_harness claude claude
  harness_binary claude 'true'
  cat >"$OSHBX_CFG/plugins/claude/plugin.sh" <<'PLUGIN'
claude_session_pre() {
  log "HARNESS=$HARNESS CMD=$CMD SANDBOX_NAME=$SANDBOX_NAME TOP=$TOP TARGET=$TARGET STATE=$STATE WORK=$WORK"
}
claude_push_post() { log "in a push: HARNESS='$HARNESS' CMD=$CMD CHECKOUTS=${#CHECKOUTS[@]}"; }
PLUGIN
  trust claude
  run oshbx "$d" claude
  assert_success
  assert_output --partial "HARNESS=claude CMD=session SANDBOX_NAME=$(sb_name "$d") TOP=$d TARGET=/sandbox/proj"
  assert_output --partial "STATE=$OSHBX_STATE_DIR/$(sb_name "$d").env WORK=$TMPDIR/oshbx/work."
  run oshbx "$d" push
  assert_output --partial "in a push: HARNESS='' CMD=push CHECKOUTS=0"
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

@test "plugin-api: A path of the conf (A name with a blank in it): a volume, a directory or an entry with a blank stops oshbx, which prints the line" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'mount shared tools /mnt/x\n' | conf_plugin mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'mount shared tools /mnt/x'
  assert_output --partial 'the form is: mount VOLUME DIR [ro]'
  printf 'persist "/sandbox/my data"\n' | write_conf mine
  run oshbx "$d" pull
  assert_refused mine "$OSHBX_CFG/plugins/mine/plugin.conf" 'persist "/sandbox/my data"'
  assert_output --partial "a value isn't quoted"
}
