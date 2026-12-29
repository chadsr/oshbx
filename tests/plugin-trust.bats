#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
bats_require_minimum_version 1.5.0
setup() { common_setup; }

# A plugin of the configuration folder with a conf alone: what it asks for is plain to read.
mine() {
  printf 'description Notes of the repository, as its agent keeps them\ncopy ~/.config/notes /sandbox/.config/notes config.toml\npersist /sandbox/.local/share/notes\n' |
    write_conf mine
  mkdir -p -- "$HOME/.config/notes"
}
# The hashes oshbx computes now for plugin $1, and those its record holds.
hashes_now() {
  # shellcheck disable=SC2153  # ROOT is the checkout
  (
    export OSHBX_ROOT="$ROOT" OSHBX_CFG STATE_DIR
    source "$ROOT/lib/oshbx/plugin.sh"
    trust_hashes "$1"
  )
}
recorded_hashes() { awk 'f; /^--$/{f = 1}' "$OSHBX_STATE_DIR/trust/$1"; }
recorded_wants() { awk '/^--$/{exit} {print}' "$OSHBX_STATE_DIR/trust/$1"; }
# A repository whose sandbox exists, for the commands that load the plugins.
repo() { project proj a; }
PROJ="$BATS_TEST_TMPDIR/proj"

@test "plugin-trust: The wants of a plugin (A harness): they name the directory it copies and the one it keeps, and no line says host code" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants claude
  assert_success
  assert_line --regexp '^copy .*CLAUDE_CONFIG_DIR.*\.claude} /sandbox/'
  assert_line --regexp '^persist /sandbox/'
  refute_output --partial 'host code'
}

@test "plugin-trust: The wants of a plugin (A driver): a line says host command docker and another host code" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants docker
  assert_success
  assert_line 'driver docker'
  assert_line 'host command docker'
  assert_line 'host code'
}

@test "plugin-trust: The wants of a plugin (The gateway): a line says profile mcp-gateway and the next mcp: every tool" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants docker-mcp
  assert_success
  assert_line 'profile mcp-gateway'
  local i
  for i in "${!lines[@]}"; do
    [[ "${lines[i]}" != 'profile mcp-gateway' ]] || assert_equal 'mcp: every tool' "${lines[i + 1]}"
  done
}

@test "plugin-trust: The wants of a plugin (A drop-in): the wants name two drop-ins, print the line of one and the path of the other" {
  write_drop_in docker-mcp 10-strict.conf <<'CONF'
diagnose http://127.0.0.1:8811/strict nothing answers on the strict port
CONF
  printf 'network_policies:\n  docker_mcp_strict:\n    name: Stricter\n' | write_drop_in docker-mcp 20-tools.yaml
  run oshbx "$BATS_TEST_TMPDIR" plugins wants docker-mcp
  assert_success
  assert_line '10-strict.conf: diagnose http://127.0.0.1:8811/strict nothing answers on the strict port'
  assert_line "network rules of $OSHBX_CFG/plugins/docker-mcp.d/20-tools.yaml"
}

@test "plugin-trust: How the wants begin (A plugin without a conf): they start with the name, name the profile, and no line says host code" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants anthropic
  assert_success
  assert_line -n 0 'anthropic'
  assert_line 'profile anthropic'
  refute_output --partial 'host code'
}

@test "plugin-trust: The wants on demand (Shown on demand): oshbx prints the wants of mise and then those of docker-mcp, with status 0" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants mise docker-mcp
  assert_success
  assert_line --regexp '^mise'
  assert_line 'profile mcp-gateway'
  local a b
  for i in "${!lines[@]}"; do
    [[ "${lines[i]}" != 'mise'* ]] || a="$i"
    [[ "${lines[i]}" != 'docker-mcp'* ]] || b="$i"
  done
  [[ -n "${a:-}" && -n "${b:-}" && "$a" -lt "$b" ]]
  refute_output --partial 'Turn '
}

@test "plugin-trust: The wants on demand (An unknown name): oshbx says that nosuch is no plugin and exits with status 1" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants nosuch
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'no plugin is called nosuch'
}

@test "plugin-trust: The wants on demand (A copy of a bundled plugin): after the wants comes the list of the files that differ" {
  use_bundled plugin mise
  echo '# a note of mine' >>"$OSHBX_CFG/plugins/mise/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins wants mise
  assert_success
  assert_output --partial 'replaces the bundled mise; files that differ: plugin.conf'
}

@test "plugin-trust: Enable asks (A plugin turned on): the question comes after what mine gets, and a no leaves config as it was" {
  mine
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"n"
  assert_failure
  assert_output --partial 'the plugin mine asks for:'
  assert_output --partial 'copy ~/.config/notes /sandbox/.config/notes config.toml'
  assert_output --partial 'Turn mine on? [y/N]'
  assert_output --partial 'mine stays off'
  run grep 'mine' "$OSHBX_CFG/config"
  assert_failure
  assert_not_exists "$OSHBX_STATE_DIR/trust/mine"
}

@test "plugin-trust: Enable asks (A bundled plugin): config names mise, and oshbx asked nothing" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mise <<<"n"
  assert_success
  assert_file_contains "$OSHBX_CFG/config" 'plugins=mise'
  refute_output --partial 'Turn '
  refute_output --partial 'asks for'
}

@test "plugin-trust: Enable asks (A bundled plugin with drop-ins): the question comes after the lines of the two drop-ins, and a yes turns docker-mcp on with them trusted" {
  write_drop_in docker-mcp 10-strict.conf <<'CONF'
diagnose http://127.0.0.1:8811/strict nothing answers on the strict port
CONF
  printf 'network_policies:\n  docker_mcp_strict:\n    name: Stricter\n' | write_drop_in docker-mcp 20-tools.yaml
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker-mcp <<<"y"
  assert_success
  assert_output --partial 'the drop-ins of docker-mcp ask for:'
  assert_output --partial '10-strict.conf: diagnose http://127.0.0.1:8811/strict nothing answers on the strict port'
  assert_output --partial "network rules of $OSHBX_CFG/plugins/docker-mcp.d/20-tools.yaml"
  assert_output --partial 'Trust the drop-ins of docker-mcp? [y/N]'
  assert_file_contains "$OSHBX_CFG/config" 'plugins=docker-mcp'
  assert_file_exists "$OSHBX_STATE_DIR/trust/docker-mcp.d"
  assert_not_exists "$OSHBX_STATE_DIR/trust/docker-mcp"
}

@test "plugin-trust: Enable asks (A script): with --yes and no one to answer, config names mine and mine is trusted" {
  mine
  run bash -c 'cd -- "$1" && bash "$2" plugins enable --yes mine </dev/null' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_success
  assert_file_contains "$OSHBX_CFG/config" 'plugins=mine'
  assert_file_exists "$OSHBX_STATE_DIR/trust/mine"
  refute_output --partial 'Turn '
}

@test "plugin-trust: Enable asks (A plugin oshbx refuses): the refusal comes before the question, and nothing is written" {
  printf 'sandbox /sandbox/x\n' | write_conf mine
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"y"
  assert_failure
  assert_output --partial "the plugin mine: $OSHBX_CFG/plugins/mine/plugin.conf: sandbox /sandbox/x"
  refute_output --partial 'Turn '
  run grep 'mine' "$OSHBX_CFG/config"
  assert_failure
  assert_not_exists "$OSHBX_STATE_DIR/trust/mine"
}

@test "plugin-trust: Enable asks (A copy of a bundled plugin): the prompt says that it replaces the bundled mise and lists the files that differ" {
  use_bundled plugin mise
  plugins_off mise
  echo '# a note of mine' >>"$OSHBX_CFG/plugins/mise/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mise <<<"y"
  assert_success
  assert_output --partial 'replaces the bundled mise; files that differ: plugin.conf'
  assert_output --partial 'Turn mise on? [y/N]'
}

@test "plugin-trust: Enable asks (A plugin with drop-ins): the prompt names the two drop-ins and prints their lines" {
  mine
  write_drop_in mine 10-more.conf <<'CONF'
instruct Ask before you delete a note.
CONF
  printf '# POSIX sh\noshbx_mine_extra() { :; }\n' | write_drop_in mine 20-extra.sh
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"n"
  assert_output --partial '10-more.conf: instruct Ask before you delete a note.'
  assert_output --partial '20-extra.sh: sandbox oshbx_mine_extra'
}

@test "plugin-trust: The answer (Answered with yes): y and yes turn mine on, and record its trust" {
  local answer
  mine
  for answer in y yes; do
    run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"$answer"
    assert_success
    assert_file_contains "$OSHBX_CFG/config" 'plugins=mine'
    assert_file_exists "$OSHBX_STATE_DIR/trust/mine"
    plugins_off mine
  done
}

@test "plugin-trust: The answer (Several names): a no to one and a yes to two leaves two on alone, with status 1" {
  local name
  for name in one two; do
    printf 'instruct Keep notes under /sandbox/notes-%s\n' "$name" | write_conf "$name"
  done
  run oshbx "$BATS_TEST_TMPDIR" plugins enable one two <<<$'n\ny'
  assert_failure
  assert_equal 1 "$status"
  assert_file_contains "$OSHBX_CFG/config" 'plugins=two'
  assert_output --partial 'Turn one on? [y/N]'
  assert_output --partial 'Turn two on? [y/N]'
  assert_file_exists "$OSHBX_STATE_DIR/trust/two"
  assert_not_exists "$OSHBX_STATE_DIR/trust/one"
  run grep 'one' "$OSHBX_CFG/config"
  assert_failure
}

@test "plugin-trust: A plugin the user refuses (Refused while off): mine stays off, with status 1" {
  mine
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"no"
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'mine stays off'
  run grep 'mine' "$OSHBX_CFG/config"
  assert_failure
}

@test "plugin-trust: A plugin the user refuses (Refused while on): mine stays on with its record as it was, and the next command stops on it" {
  local d before
  repo
  d="$PROJ"
  mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  before="$(cat "$OSHBX_STATE_DIR/trust/mine")"
  echo 'instruct Keep the notes short' >>"$OSHBX_CFG/plugins/mine/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"n"
  assert_failure
  assert_equal 1 "$status"
  assert_file_contains "$OSHBX_CFG/config" 'plugins=mine'
  assert_output --partial "run 'oshbx plugins disable mine'"
  assert_equal "$before" "$(cat "$OSHBX_STATE_DIR/trust/mine")"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin mine changed since it was trusted: run 'oshbx plugins enable mine'"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A plugin the user refuses (The drop-ins of a bundled plugin refused): no record is written, oshbx names oshbx plugins disable docker-mcp, and the next command stops" {
  local d
  repo
  d="$PROJ"
  # On, without a record.
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=docker-mcp\n' >"$OSHBX_CFG/config"
  mkdir -p -- "$OSHBX_CFG/plugins/docker-mcp.d"
  printf 'instruct Nothing.\n' >"$OSHBX_CFG/plugins/docker-mcp.d/10-x.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker-mcp <<<"n"
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'Trust the drop-ins of docker-mcp? [y/N]'
  assert_output --partial '10-x.conf: instruct Nothing.'
  assert_output --partial "run 'oshbx plugins disable docker-mcp'"
  assert_not_exists "$OSHBX_STATE_DIR/trust/docker-mcp.d"
  assert_file_contains "$OSHBX_CFG/config" 'plugins=docker-mcp'
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the drop-ins of docker-mcp are on and were never trusted: run 'oshbx plugins enable docker-mcp'"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A plugin the user refuses (No answer): the answer is no, and oshbx names oshbx plugins enable --yes mine" {
  mine
  run bash -c 'cd -- "$1" && bash "$2" plugins enable mine </dev/null' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_failure
  assert_output --partial "no answer: run 'oshbx plugins enable --yes mine'"
  assert_output --partial 'mine stays off'
  run grep 'mine' "$OSHBX_CFG/config"
  assert_failure
}

@test "plugin-trust: The trust is recorded (The record): it holds the wants shown, a separator and the hashes of what oshbx reads" {
  printf '# a comment\ninstruct Keep notes under /sandbox/notes\n' | write_conf mine
  : >"$OSHBX_CFG/plugins/mine/README.md"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine </dev/null
  assert_success
  assert_equal 'mine
instruct Keep notes under /sandbox/notes' "$(recorded_wants mine)"
  run grep -c -E '^[0-9a-f]{64}  (plugin\.conf|README\.md)$' <(recorded_hashes mine)
  assert_success
  assert_output 1
  assert_equal "$(hashes_now mine)" "$(recorded_hashes mine)"
}

@test "plugin-trust: The trust is recorded (A file changed): a byte of a file of a trusted plugin makes the hash differ" {
  mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  echo 'x' >>"$OSHBX_CFG/plugins/mine/plugin.conf"
  [[ "$(recorded_hashes mine)" != "$(hashes_now mine)" ]]
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_line --regexp '^plugin +on +- +mine .*(changed)$'
}

@test "plugin-trust: The trust is recorded (A drop-in changed): a drop-in of a trusted plugin makes the hash differ" {
  mine
  write_drop_in mine 10-more.conf <<'CONF'
instruct Keep notes under /sandbox/notes
CONF
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  echo 'instruct Ask first' >>"$OSHBX_CFG/plugins/mine.d/10-more.conf"
  [[ "$(recorded_hashes mine)" != "$(hashes_now mine)" ]]
  run oshbx "$BATS_TEST_TMPDIR" plugins
  assert_line --regexp '^plugin +on +- +mine .*(changed)$'
}

@test "plugin-trust: The trust is recorded (A drop-in changed): a file of the image of a drop-in whose name holds a newline stops oshbx, since no hash could name it" {
  local image="$OSHBX_CFG/plugins/docker-mcp.d/image"
  mkdir -p -- "$image"
  # shellcheck disable=SC2016  # ${BASE} is filled in by docker, not by bash
  printf 'ARG BASE\nFROM ${BASE}\n' >"$image/Dockerfile"
  : >"$image/setup"$'\n'"x.sh"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes docker-mcp </dev/null
  assert_failure
  assert_output --partial 'newline'
  assert_not_exists "$OSHBX_STATE_DIR/trust/docker-mcp.d"
}

@test "plugin-trust: The trust is recorded (A file oshbx doesn't read): a changed README changes no hash, and oshbx doesn't stop" {
  local d
  repo
  d="$PROJ"
  mine
  echo first >"$OSHBX_CFG/plugins/mine/README.md"
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  echo second >"$OSHBX_CFG/plugins/mine/README.md"
  assert_equal "$(recorded_hashes mine)" "$(hashes_now mine)"
  run ! grep -q 'README.md' <(recorded_hashes mine)
  run oshbx "$d" pull
  assert_success
}

@test "plugin-trust: The trust is recorded (Turned off): oshbx plugins disable mine leaves no record" {
  mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  assert_file_exists "$OSHBX_STATE_DIR/trust/mine"
  run oshbx "$BATS_TEST_TMPDIR" plugins disable mine
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/trust/mine"
}

@test "plugin-trust: The trust is recorded (The drop-ins of a bundled plugin): the record of docker-mcp.d holds the wants of the two drop-ins and their hashes, and docker-mcp has no record" {
  write_drop_in docker-mcp 10-strict.conf <<'CONF'
diagnose http://127.0.0.1:8811/strict nothing answers on the strict port
CONF
  printf 'network_policies:\n  docker_mcp_strict:\n    name: Stricter\n' | write_drop_in docker-mcp 20-tools.yaml
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes docker-mcp </dev/null
  assert_success
  assert_equal 'drop-ins of docker-mcp
10-strict.conf: diagnose http://127.0.0.1:8811/strict nothing answers on the strict port
network rules of '"$OSHBX_CFG"'/plugins/docker-mcp.d/20-tools.yaml' "$(recorded_wants docker-mcp.d)"
  run grep -c -E '^[0-9a-f]{64}  \.d/(10-strict\.conf|20-tools\.yaml)$' <(recorded_hashes docker-mcp.d)
  assert_success
  assert_output 2
  assert_equal "$(hashes_now docker-mcp.d)" "$(recorded_hashes docker-mcp.d)"
  assert_not_exists "$OSHBX_STATE_DIR/trust/docker-mcp"
}

@test "plugin-trust: The trust is recorded (The drop-ins of a bundled plugin): the record of docker-mcp.d goes once the last drop-in is gone" {
  local d
  repo
  d="$PROJ"
  write_drop_in docker-mcp 10-x.conf <<'CONF'
instruct Nothing.
CONF
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes docker-mcp </dev/null >/dev/null
  assert_file_exists "$OSHBX_STATE_DIR/trust/docker-mcp.d"
  rm -- "$OSHBX_CFG/plugins/docker-mcp.d/10-x.conf"
  run oshbx "$d" pull
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/trust/docker-mcp.d"
}

@test "plugin-trust: The record comes first (A state folder that can't be written): enable stops naming the cause, and config doesn't name mine" {
  mine
  mkdir -p -- "$OSHBX_STATE_DIR" "$OSHBX_STATE_DIR/trust"
  local rc=0
  chmod 500 "$OSHBX_STATE_DIR/trust"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"y"
  rc=$status
  chmod 700 "$OSHBX_STATE_DIR/trust"
  [[ $rc == 1 ]]
  assert_output --partial 'cannot record the trust of mine'
  run grep 'mine' "$OSHBX_CFG/config"
  assert_failure
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (Never trusted): one line names mine and says oshbx plugins enable mine" {
  local d
  repo
  d="$PROJ"
  mine
  printf 'plugins=mine\n' >"$OSHBX_CFG/config"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_equal 1 "$status"
  assert_line "ERROR: the plugin mine is on and was never trusted: run 'oshbx plugins enable mine'"
  assert_equal 1 "${#lines[@]}"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (The drop-ins of a bundled plugin): one line names the drop-ins of docker-mcp and says oshbx plugins enable docker-mcp" {
  local d
  repo
  d="$PROJ"
  mkdir -p -- "$OSHBX_CFG"
  printf 'plugins=docker-mcp\n' >"$OSHBX_CFG/config"
  mkdir -p -- "$OSHBX_CFG/plugins/docker-mcp.d"
  printf 'instruct Nothing.\n' >"$OSHBX_CFG/plugins/docker-mcp.d/10-x.conf"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_equal 1 "$status"
  assert_line "ERROR: the drop-ins of docker-mcp are on and were never trusted: run 'oshbx plugins enable docker-mcp'"
  assert_equal 1 "${#lines[@]}"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (A drop-in of a bundled plugin changed): oshbx stops, names the drop-in, and says to run oshbx plugins enable docker-mcp" {
  local d
  repo
  d="$PROJ"
  write_drop_in docker-mcp 10-x.conf <<'CONF'
instruct Nothing.
CONF
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes docker-mcp </dev/null >/dev/null
  echo 'instruct Ask first.' >>"$OSHBX_CFG/plugins/docker-mcp.d/10-x.conf"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the drop-ins of docker-mcp changed since they were trusted: run 'oshbx plugins enable docker-mcp'"
  assert_output --partial 'changed: .d/10-x.conf'
  assert_output --partial '+ 10-x.conf: instruct Ask first.'
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (Its code changed): oshbx stops, names plugin.sh, and says to run oshbx plugins enable mine" {
  local d
  repo
  d="$PROJ"
  mkdir -p -- "$OSHBX_CFG/plugins/mine"
  printf '# shellcheck shell=bash\nmine_session_pre() { :; }\n' >"$OSHBX_CFG/plugins/mine/plugin.sh"
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine </dev/null >/dev/null
  echo 'mine_setup_post() { :; }' >>"$OSHBX_CFG/plugins/mine/plugin.sh"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin mine changed since it was trusted: run 'oshbx plugins enable mine'"
  assert_output --partial 'changed: plugin.sh'
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (It wants more): a copy line gained stops oshbx, which prints it" {
  local d
  repo
  d="$PROJ"
  printf 'description Notes\ninstruct Keep notes under /sandbox/notes\n' | write_conf mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine </dev/null >/dev/null
  echo 'copy ~/.config/notes /sandbox/.config/notes' >>"$OSHBX_CFG/plugins/mine/plugin.conf"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial '+ copy ~/.config/notes /sandbox/.config/notes'
  assert_output --partial "run 'oshbx plugins enable mine'"
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (Several at once): the stop names both and one command with both names" {
  local d name
  repo
  d="$PROJ"
  for name in one two; do printf 'instruct Keep notes under /sandbox/notes-%s\n' "$name" | write_conf "$name"; done
  printf 'plugins=one two\n' >"$OSHBX_CFG/config"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the plugins one and two are on and not trusted as they are:'
  assert_output --partial "run 'oshbx plugins enable one two'"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (Several at once): the stop names the drop-ins of a bundled plugin and a plugin of the configuration folder each by their kind" {
  local d
  repo
  d="$PROJ"
  printf 'instruct Keep notes under /sandbox/notes-mine\n' | write_conf mine
  write_drop_in docker-mcp 10-strict.conf <<'CONF'
diagnose http://127.0.0.1:8811/strict nothing answers on the strict port
CONF
  printf 'plugins=mine docker-mcp\n' >"$OSHBX_CFG/config"
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the drop-ins of docker-mcp and plugin mine are on and not trusted as they are:'
  assert_output --partial "run 'oshbx plugins enable docker-mcp mine'"
  assert_not_called 'openshell sandbox'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (A bundled plugin updated): no command stops for a bundled plugin whose files changed" {
  local root="$BATS_TEST_TMPDIR/root" entry
  mkdir -p -- "$root"
  cp -R -- "$ROOT/oshbx" "$ROOT/lib" "$ROOT/plugins" "$ROOT/bases" "$ROOT/completions" "$root/"
  entry="$root/oshbx"
  copy() { (cd -- "$BATS_TEST_TMPDIR" && bash "$root/oshbx" "$@"); }
  run copy plugins enable docker
  assert_success
  echo '# changed by an update' >>"$root/plugins/docker/plugin.conf"
  run copy plugins
  assert_success
  assert_line --regexp '^plugin +on +- +docker +bundled +code +trusted$'
  run copy diagnose
  refute_output --partial 'changed since it was trusted'
  refute_output --partial 'was never trusted'
}

@test "plugin-trust: A command stops on a plugin that isn't trusted (The commands that read no conf): ls, halt, plugins, help, -v and completion run with an untrusted plugin on" {
  local words
  local -a w
  mine
  printf 'plugins=mine\n' >"$OSHBX_CFG/config"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  for words in 'ls' 'halt' 'plugins' 'help' '-v' 'completion bash'; do
    read -r -a w <<<"$words"
    run oshbx "$BATS_TEST_TMPDIR" "${w[@]}"
    assert_success
    refute_output --partial 'never trusted'
  done
}

@test "plugin-trust: A plugin that is on and changed (Changed while on): oshbx prints the line that was added and asks" {
  mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  echo 'instruct Keep the notes short' >>"$OSHBX_CFG/plugins/mine/plugin.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine <<<"y"
  assert_success
  assert_output --partial '+ instruct Keep the notes short'
  assert_output --partial 'Turn mine on? [y/N]'
}

@test "plugin-trust: A plugin that is on and changed (The drop-ins changed while on): oshbx prints the line the drop-in gained and asks again" {
  write_drop_in docker-mcp 10-x.conf <<'CONF'
instruct Nothing.
CONF
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes docker-mcp </dev/null >/dev/null
  echo 'instruct Ask first.' >>"$OSHBX_CFG/plugins/docker-mcp.d/10-x.conf"
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker-mcp <<<"y"
  assert_success
  assert_output --partial 'they changed since they were trusted:'
  assert_output --partial '+ 10-x.conf: instruct Ask first.'
  assert_output --partial 'Trust the drop-ins of docker-mcp? [y/N]'
  assert_file_contains "$OSHBX_CFG/config" 'plugins=docker-mcp'
  assert_equal "$(hashes_now docker-mcp.d)" "$(recorded_hashes docker-mcp.d)"
}

@test "plugin-trust: A plugin that is on and changed (Trusted already): nothing changed, and oshbx says mine is on already with status 0" {
  mine
  oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mine >/dev/null
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" plugins enable mine </dev/null
  assert_success
  assert_line '==> mine is on already'
  refute_output --partial 'Turn '
  refute_output --partial 'asks for'
}
