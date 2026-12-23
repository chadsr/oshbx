#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

two_agents() {
  local d="$BATS_TEST_TMPDIR/$1"
  configured "$1"
  git -C "$d" commit -q --allow-empty -m init
  use_bundled base alpine
  use_bundled plugin docker
  stub_harness claude claude
  stub_harness opencode opencode
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude 'printf "%s %s" claude "$PWD" >"$OSHBX_TEST_ROOT/ran"'
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary opencode 'printf "%s %s" opencode "$PWD" >"$OSHBX_TEST_ROOT/ran"'
  printf '%s\n' "$d"
}

@test "command-interface: Usage (An option elsewhere): with no configuration at all, the usage names every command, with --with apart" {
  local err="$BATS_TEST_TMPDIR/err"
  run bash -c 'cd -- "$1" && bash "$2" --force 2>"$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$err"
  assert_failure
  assert_equal 1 "$status"
  assert_output ''
  run grep -c 'usage: oshbx' "$err"
  assert_success
  assert_output 1
  local c
  for c in 'oshbx \[--with PATH\]\.\.\. \[dir\]' 'oshbx \[--with PATH\]\.\.\. <harness> \[dir\]' 'oshbx -v \| oshbx --version' \
    'oshbx push \[--with PATH\]\.\.\. \[dir\]' 'oshbx pull \[--force\] \[dir\]' 'oshbx stop \[dir\]' \
    'oshbx rebuild \[dir\]' 'oshbx discard \[--state\] \[dir\]' 'oshbx setup' \
    'oshbx ls' 'oshbx prune \[--state\]' 'oshbx halt' 'oshbx diagnose' 'oshbx help' 'oshbx completion bash|zsh|fish' \
    'plugins \[enable \[--yes\] NAME\.\.\. \| disable NAME\.\.\. \| wants NAME\.\.\. \| GROUP \[default NAME\]\]'; do
    run grep -q -- "$c" "$err"
    assert_success
  done
}

@test "command-interface: Usage (oshbx through a link): a link to the entry point, and a link to that link, find the libraries" {
  local bin="$BATS_TEST_TMPDIR/bin" link="$BATS_TEST_TMPDIR/oshbx"
  mkdir "$bin"
  ln -s "$OSHBX" "$link"
  ln -s "$link" "$bin/oshbx"
  run "$bin/oshbx" --force
  assert_failure
  assert_equal 1 "$status"
  local want line
  want='usage: oshbx [--with PATH]... [dir] | oshbx -v | oshbx --version'
  while IFS= read -r line; do want+=$'\n'"       ${line}"; done <<'LINES'
oshbx [--with PATH]... <harness> [dir]
oshbx push [--with PATH]... [dir]
oshbx pull [--force] [dir]
oshbx stop [dir]
oshbx rebuild [dir]
oshbx discard [--state] [dir]
oshbx prune [--state]
oshbx setup
oshbx ls
oshbx halt
oshbx diagnose
oshbx help
oshbx completion bash|zsh|fish
oshbx plugins [enable [--yes] NAME... | disable NAME... | wants NAME... | GROUP [default NAME]]
LINES
  assert_output "$want"
}

@test "command-interface: The usage of one command (help): oshbx help prints the usage to stdout with status 0, beside a directory named help, and starts no session" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$d/help"
  forget_calls
  run oshbx "$d" help
  assert_success
  assert_line -n 0 'usage: oshbx [--with PATH]... [dir] | oshbx -v | oshbx --version'
  assert_line --partial 'oshbx plugins [enable [--yes] NAME... | disable NAME... | wants NAME... | GROUP [default NAME]]'
  run bash -c 'cd -- "$1" && bash "$2" help extra' _ "$d" "$OSHBX"
  assert_failure
  assert_output --partial 'usage: oshbx'
  run bash -c 'cd -- "$1" && bash "$2" help 2>/dev/null' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_success
  assert_line -n 0 --partial 'usage: oshbx [--with PATH]... [dir]'
  assert_not_called 'openshell sandbox exec'
}

@test "command-interface: The usage of one command (The line of a command): oshbx plugins enable without a name prints its usage line first" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable
  assert_failure
  assert_equal 1 "$status"
  assert_line -n 0 --partial 'usage: oshbx plugins enable [--yes] NAME...'
  assert_line --partial 'oshbx plugins [enable [--yes] NAME... | disable NAME... | wants NAME... | GROUP [default NAME]]'
}

# oshbx $1 prints the usage on standard error. With $2, that line of the command comes first.
usage_on_stderr() {
  local -a words
  read -r -a words <<<"$1"
  echo "oshbx $1" # printed on failure
  run bash -c 'cd -- "$1" && bash "$2" "${@:4}" 2>"$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$BATS_TEST_TMPDIR/err" "${words[@]}"
  assert_failure
  assert_equal 1 "$status"
  assert_output ''
  run cat "$BATS_TEST_TMPDIR/err"
  assert_success
  assert_line --partial 'usage: oshbx [--with PATH]... [dir] | oshbx -v | oshbx --version'
  assert_line --partial 'oshbx plugins [enable [--yes] NAME... | disable NAME... | wants NAME... | GROUP [default NAME]]'
  [[ -z "${2:-}" ]] || assert_line -n 0 --partial "$2"
}

@test "command-interface: The words of the plugins command (A word that is no subcommand): oshbx plugins list and oshbx plugins some-directory are the usage, to stderr, with status 1" {
  local words
  for words in 'plugins list' 'plugins some-directory'; do usage_on_stderr "$words"; done
  assert_not_called 'openshell'
}

@test "command-interface: The words of the plugins command (No name): oshbx plugins enable, disable or wants without a name, or with an option, is the usage, to stderr, with status 1" {
  local enable='usage: oshbx plugins enable [--yes] NAME...' disable='usage: oshbx plugins disable NAME...'
  local wants='usage: oshbx plugins wants NAME...' group='usage: oshbx plugins harness [default NAME]'
  usage_on_stderr 'plugins enable' "$enable"
  usage_on_stderr 'plugins disable' "$disable"
  usage_on_stderr 'plugins wants' "$wants"
  usage_on_stderr 'plugins enable --force' "$enable"
  usage_on_stderr 'plugins disable docker --force' "$disable"
  usage_on_stderr 'plugins disable --yes docker' "$disable"
  usage_on_stderr 'plugins enable docker --yes' "$enable"
  usage_on_stderr 'plugins harness default' "$group"
  usage_on_stderr 'plugins harness default --force' "$group"
  usage_on_stderr 'plugins credential default' 'usage: oshbx plugins credential [default NAME]'
  assert_not_called 'openshell'
}

@test "command-interface: The words of the plugins command (A third word): oshbx plugins harness default claude extra is the usage, to stderr, with status 1" {
  usage_on_stderr 'plugins harness default claude extra'
  assert_not_called 'openshell'
}

@test "command-interface: The words of the plugins command (The option of enable): oshbx plugins enable --yes mise turns mise on and asks nothing" {
  run oshbx "$BATS_TEST_TMPDIR" plugins enable --yes mise
  assert_success
  assert_output --partial 'enabled mise'
  run cat "$OSHBX_CFG/config"
  assert_output --partial 'plugins=mise'
  assert_not_called 'openshell'
}

@test "command-interface: The words of the plugins command (The wants of plugins): oshbx plugins wants mise docker-mcp prints what each asks for, with status 0" {
  run oshbx "$BATS_TEST_TMPDIR" plugins wants mise docker-mcp
  assert_success
  assert_line --partial 'mise: The tools of a repository'
  # shellcheck disable=SC2016  # a conf line keeps its dollar
  assert_output --partial 'after_push mise $TARGET'
  assert_output --partial 'profile mcp-gateway'
  assert_output --partial 'mcp: every tool'
  assert_output --partial 'instruct Save the files that an MCP tool gives you under /mnt/mcp-downloads.'
}

@test "command-interface: Command set (A repository command without a directory): oshbx push acts on the repository of the current directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a pkg/b
  run bash -c 'cd -- "$1/pkg" && bash "$2" push' _ "$d" "$OSHBX"
  assert_success
  run grep "^base_tree=" "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  assert_success
  assert_output --regexp '^base_tree=[0-9a-f]{40}$'
}

@test "command-interface: Command set (A repository command with a directory): oshbx push ../other acts on the repository that contains it" {
  local d="$BATS_TEST_TMPDIR/proj" o="$BATS_TEST_TMPDIR/other"
  project proj a
  project other b
  run bash -c 'cd -- "$1" && bash "$2" push ../other' _ "$d" "$OSHBX"
  assert_success
  run grep "^base_tree=" "$OSHBX_STATE_DIR/$(sb_name "$o").env"
  assert_success
  assert_output --regexp '^base_tree=[0-9a-f]{40}$'
}

@test "command-interface: Command set (A command outside any repository): ls, halt, prune, setup, diagnose and plugins run outside any git repository, and resolve no directory" {
  local cmd words
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  for cmd in ls halt prune setup diagnose plugins; do
    run bash -c 'cd -- "$1" && bash "$2" "$3"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$cmd"
    case "$cmd" in
    ls | halt | prune | plugins) assert_success ;;
    esac
    refute_output --partial 'not a git repository'
  done
  # plugins runs outside a repository whether it passes or fails.
  run bash -c 'cd -- "$1" && bash "$2" plugins disable opencode' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_success
  refute_output --partial 'not a git repository'
  run bash -c 'cd -- "$1" && bash "$2" plugins enable nothere' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_failure
  refute_output --partial 'not a git repository'
  run bash -c 'cd -- "$1" && bash "$2" setup' _ "$BATS_TEST_TMPDIR" "$OSHBX"
  assert_output --partial "no profiles found in $XDG_CONFIG_HOME/openshell/profiles"
  # The plugins words run outside a repository too.
  for cmd in 'plugins enable opencode' 'plugins harness' 'plugins harness default opencode'; do
    read -r -a words <<<"$cmd"
    run bash -c 'cd -- "$1" && bash "$2" "${@:4}"' _ "$BATS_TEST_TMPDIR" "$OSHBX" -- "${words[@]}"
    assert_success
    refute_output --partial 'not a git repository'
  done
}

@test "command-interface: Usage (An option elsewhere): oshbx --force and oshbx push --force are the usage, to stderr, with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'x\n' >"$d/.env"
  run oshbx "$d" push --force
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'usage: oshbx'
  run oshbx "$d" stop --anyway
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'usage: oshbx'
  run oshbx "$d" pull "$d" "$d"
  assert_failure
  assert_output --partial 'usage: oshbx'
  forget_calls
  local c
  local -a words=()
  # The with option comes before the words of a session or after push, and never without a path.
  # The words are checked before the paths: the nothere case then fails as the usage, not as a missing path.
  for c in 'pull --with .env' 'claude --with .env' '--with .env push' '--with nothere push' '--with' \
    '--state' 'push --state'; do
    read -r -a words <<<"$c"
    run oshbx "$d" "${words[@]}"
    assert_failure
    assert_equal 1 "$status"
    assert_output --partial 'usage: oshbx'
  done
  assert_not_called 'openshell'
}

@test "command-interface: Where each option goes (The option where it goes): --force after pull, --state after prune and after discard, -v alone and --with after push print no usage" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'x\n' >"$d/.env"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$d" pull --force
  assert_success
  refute_output --partial 'usage: oshbx'
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  refute_output --partial 'usage: oshbx'
  run oshbx "$d" discard --state
  assert_success
  refute_output --partial 'usage: oshbx'
  run oshbx "$BATS_TEST_TMPDIR" -v
  assert_success
  refute_output --partial 'usage: oshbx'
  assert_output --regexp '^oshbx '
  run oshbx "$d" push --with .env
  assert_success
  refute_output --partial 'usage: oshbx'
  assert_success
}

@test "command-interface: Usage (The option somewhere else): plugins disable --yes, a name before --yes, and a directory before the state flag are the usage" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" plugins disable --yes docker
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'usage: oshbx plugins disable NAME...'
  run oshbx "$BATS_TEST_TMPDIR" plugins enable docker --yes
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'usage: oshbx plugins enable [--yes] NAME...'
  run oshbx "$d" discard ../other --state
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'usage: oshbx'
  assert_not_called 'openshell sandbox'
  run grep docker "$OSHBX_CFG/config"
  assert_failure
}
@test "command-interface: The with option (Repeatable): oshbx push --with .env --with secrets sends both paths" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '.env\nsecrets/\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  mkdir -p -- "$d/secrets"
  printf 'x\n' >"$d/secrets/x"
  run oshbx "$d" push --with .env --with secrets
  assert_success
  assert_file_contains "$(sb "$d")/.env" KEY=1
  assert_file_exists "$(sb "$d")/secrets/x"
}

@test "command-interface: The with option (Before the words of a session): oshbx --with .env claude pushes .env, then the claude harness runs for that repository" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude '[[ -f .env ]] && touch "$OSHBX_TEST_ROOT/saw-env"' \
    'printf "%s %s" claude "$PWD" >"$OSHBX_TEST_ROOT/ran"'
  run oshbx "$d" --with .env claude
  assert_success
  assert_equal "claude $OSHBX_TEST_ROOT/proj" "$(cat "$OSHBX_TEST_ROOT/ran")"
  assert_file_exists "$OSHBX_TEST_ROOT/saw-env"
  # A command word alone after the pair counts as the usage, except that a plugin whose name is one still runs.
  stub_harness set set
  harness_binary set 'true'
  run oshbx "$d" --with .env set
  assert_success
  run grep -c " --workdir /sandbox/proj -- set$" "$MOCK_LOG"
  assert_success
  assert_output 1
}

@test "command-interface: The with option (A pattern): oshbx --with 'secrets/*.pem' claude pushes the .pem files of secrets, then the claude harness runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj
  printf 'secrets/\n' >"$d/.gitignore"
  mkdir -p -- "$d/secrets/old"
  printf 'one\n' >"$d/secrets/one.pem"
  printf 'two\n' >"$d/secrets/old/two.pem"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary claude '[[ -f secrets/one.pem && ! -e secrets/old ]] && touch "$OSHBX_TEST_ROOT/saw-pem"' \
    'printf "%s %s" claude "$PWD" >"$OSHBX_TEST_ROOT/ran"'
  run oshbx "$d" --with 'secrets/*.pem' claude
  assert_success
  assert_equal "claude $OSHBX_TEST_ROOT/proj" "$(cat "$OSHBX_TEST_ROOT/ran")"
  assert_file_exists "$OSHBX_TEST_ROOT/saw-pem"
}

@test "command-interface: The with option (Relative to where oshbx runs): oshbx push --with local.env, run in pkg, sends pkg/local.env at that path" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'local.env\n' >"$d/.gitignore"
  mkdir -p -- "$d/pkg"
  printf 'KEY=1\n' >"$d/pkg/local.env"
  run oshbx "$d/pkg" push --with local.env
  assert_success
  assert_file_contains "$(sb "$d")/pkg/local.env" KEY=1
}

@test "command-interface: The harness word (A harness on the command line): oshbx claude starts a session of the claude harness for the current directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj
  run oshbx "$d" claude
  assert_success
  assert_equal "claude $OSHBX_TEST_ROOT/proj" "$(cat "$OSHBX_TEST_ROOT/ran")"
  run grep "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- claude$" "$MOCK_LOG"
  assert_success
}

@test "command-interface: A word that isn't a command or a harness is a directory (A path): a first word that names no harness is the directory, and the default harness runs there" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  stub_harness a a
  harness_binary a 'true'
  mkdir -p -- "$d/inner"
  printf 'x\n' >"$d/inner/x"
  run bash -c 'cd -- "$1" && bash "$2" ./inner' _ "$d" "$OSHBX"
  assert_success
  run grep "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj/inner -- a$" "$MOCK_LOG"
  assert_success
}

@test "command-interface: Command names win over harnesses (A plugin named like a command): a plugin directory named pull stops oshbx, which runs nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/pull"
  printf 'harness whatever\n' >"$OSHBX_CFG/plugins/pull/plugin.conf"
  plugins_on pull
  forget_calls
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "the plugin pull is named like a command"
  assert_output --partial "$OSHBX_CFG/plugins/pull"
  run cat "$MOCK_LOG"
  assert_output ''
}

@test "command-interface: Command names win over harnesses (A plugin named sync): a plugin directory named sync stops oshbx: the lock of its session would be the lock of every sync" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/sync"
  printf 'harness whatever\n' >"$OSHBX_CFG/plugins/sync/plugin.conf"
  plugins_on sync
  forget_calls
  run oshbx "$d" sync
  assert_failure
  assert_output --partial 'no plugin is called sync'
  assert_output --partial "$OSHBX_CFG/plugins/sync"
  run cat "$MOCK_LOG"
  assert_output ''
}

@test "command-interface: Command names win over harnesses (A plugin named as a group): a plugin directory named harness stops oshbx, names the directory, and runs nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$OSHBX_CFG/plugins/harness"
  printf 'harness whatever\n' >"$OSHBX_CFG/plugins/harness/plugin.conf"
  plugins_on harness
  forget_calls
  run oshbx "$d" harness
  assert_failure
  assert_output --partial "the plugin harness is named as a group"
  assert_output --partial "$OSHBX_CFG/plugins/harness"
  run cat "$MOCK_LOG"
  assert_output ''
}

@test "command-interface: A harness before a directory (The harness runs): a harness that is on wins over a directory of its name" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj
  mkdir -p -- "$d/claude"
  printf 'x\n' >"$d/claude/x"
  run oshbx "$d" claude
  assert_success
  assert_equal "claude $OSHBX_TEST_ROOT/proj" "$(cat "$OSHBX_TEST_ROOT/ran")"
  run grep -c -- " --workdir /sandbox/proj -- claude" "$MOCK_LOG"
  assert_success
  assert_output 1
}

@test "command-interface: A harness before a directory (The directory is opened): oshbx ./claude runs the default harness for the repository of that directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
  mkdir -p -- "$d/claude"
  printf 'x\n' >"$d/claude/x"
  run oshbx "$d" ./claude
  assert_success
  assert_equal "claude $OSHBX_TEST_ROOT/proj/claude" "$(cat "$OSHBX_TEST_ROOT/ran")"
  run grep "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj/claude -- claude$" "$MOCK_LOG"
  assert_success
}

@test "command-interface: Directory resolution (Run from a subdirectory): the whole repository is synced, and the harness starts in the sandbox's copy of the subdirectory" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  stub_harness a a
  use_bundled base alpine
  harness_binary a 'true'
  mkdir -p -- "$d/pkg/sub"
  printf 'b\n' >"$d/pkg/sub/b"
  printf 'a\n' >"$d/a"
  git -C "$d" add -A
  git -C "$d" commit -qm files
  run bash -c 'cd -- "$1/pkg/sub" && bash "$2"' _ "$d" "$OSHBX"
  assert_success
  run grep "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj/pkg/sub -- a$" "$MOCK_LOG"
  assert_success
  assert_file_exists "$(sb "$d")/a"
  assert_file_exists "$(sb "$d")/pkg/sub/b"
}

@test "command-interface: The exit status of a session (The harness fails): the pull at exit runs, and oshbx exits with the status of the harness" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo agent >>"$PWD/a"; exit 3'
  run oshbx "$d"
  assert_equal 3 "$status"
  assert_file_contains "$d/a" agent
}

@test "command-interface: Usage (An extra word): a word after ls, help, halt, prune, setup or diagnose is the usage, and so is a second directory" {
  local c
  local -a words=()
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  for c in 'ls some-directory' 'help some-directory' 'halt some-directory' 'prune some-directory' 'prune --state extra' 'setup some-directory' 'diagnose some-directory' 'pull a b'; do
    read -r -a words <<<"$c"
    run oshbx "$BATS_TEST_TMPDIR" "${words[@]}"
    assert_failure
    assert_output --partial 'usage: oshbx'
  done
  assert_not_called 'openshell'
}

@test "command-interface: Usage (The option of prune): oshbx prune --state prunes with the saved state, and --state after anything else is the usage" {
  local c
  local -a words=()
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune --state
  assert_success
  assert_output '==> nothing to prune'
  forget_calls
  for c in '--state' 'push --state' 'pull --force --state' 'prune --state --state'; do
    read -r -a words <<<"$c"
    run oshbx "$BATS_TEST_TMPDIR" "${words[@]}"
    assert_failure
    assert_equal 1 "$status"
    assert_output --partial 'usage: oshbx'
  done
  assert_not_called 'openshell'
}

@test "command-interface: Usage (An option that is gone): oshbx prune --volumes is the usage, on stderr, with status 1" {
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  run oshbx "$BATS_TEST_TMPDIR" prune --volumes
  assert_failure
  assert_equal 1 "$status"
  assert_output --partial 'oshbx prune [--state]'
  assert_not_called 'openshell'
}

@test "command-interface: Version (Version from a checkout): --version and -v print git describe outside any repo and without config" {
  local want flag err="$BATS_TEST_TMPDIR/err"
  want="oshbx $(git -C "$ROOT" describe --always --dirty)"
  for flag in --version -v; do
    run bash -c 'cd -- "$1" && bash "$2" "$3" 2>"$4"' _ "$BATS_TEST_TMPDIR" "$OSHBX" "$flag" "$err"
    assert_success
    assert_output "$want"
    assert_equal '' "$(cat "$err")"
  done
  assert_not_called 'openshell'
}

@test "command-interface: Version (Version from a release archive): git archive fills in an annotated tag, and a copied folder without .git prints unknown" {
  local src="$BATS_TEST_TMPDIR/src" dist="$BATS_TEST_TMPDIR/dist" outer="$BATS_TEST_TMPDIR/outer" flag
  mkdir -p -- "$src/lib" "$dist"
  cp -- "$ROOT/oshbx" "$ROOT/.gitattributes" "$src/"
  cp -R -- "$ROOT/lib/oshbx" "$src/lib/"
  git init -q -b main "$src"
  git -C "$src" add -A
  git -C "$src" commit -qm init
  git -C "$src" tag -a v1.2.3 -m v1.2.3
  git -C "$src" archive v1.2.3 | tar -x -C "$dist"
  [[ ! -e "$dist/.git" ]]
  for flag in --version -v; do
    run bash -c 'cd -- "$1" && bash "$2" "$3"' _ "$BATS_TEST_TMPDIR" "$dist/oshbx" "$flag"
    assert_success
    assert_output 'oshbx v1.2.3'
  done

  # A copied checkout inside an unrelated tagged repo must not pick up the parent's tag.
  git init -q -b main "$outer"
  git -C "$outer" commit -q --allow-empty -m init
  git -C "$outer" tag -a v9.9.9 -m v9.9.9
  mkdir -p -- "$outer/sub/lib"
  cp -- "$ROOT/oshbx" "$outer/sub/"
  cp -R -- "$ROOT/lib/oshbx" "$outer/sub/lib/"
  run bash "$outer/sub/oshbx" --version
  assert_success
  assert_output 'oshbx unknown'
}

@test "command-interface: Version (A word after version): extra words or version after a command print usage and exit 1" {
  local c
  local -a words=()
  for c in '--version extra' '-v extra' 'push --version'; do
    read -r -a words <<<"$c"
    run oshbx "$BATS_TEST_TMPDIR" "${words[@]}"
    assert_failure
    assert_equal 1 "$status"
    assert_output --partial 'usage: oshbx'
  done
}

@test "command-interface: The completion command (The completion script): each shell prints its completion script through a link, outside any repository and without a configuration file" {
  local bin="$BATS_TEST_TMPDIR/bin" link="$BATS_TEST_TMPDIR/oshbx" shell file
  mkdir "$bin"
  ln -s "$OSHBX" "$link"
  ln -s "$link" "$bin/oshbx"
  for shell in bash zsh fish; do
    case $shell in bash) file=oshbx.bash ;; zsh) file=_oshbx ;; fish) file=oshbx.fish ;; esac
    run "$bin/oshbx" completion "$shell"
    assert_success
    assert_output "$(cat "$ROOT/completions/$file")"
  done
  assert_not_called 'openshell'
}

@test "command-interface: The completion command (A word after completion): a missing shell, an unknown shell or a second word is the usage" {
  local c
  local -a words=()
  for c in 'completion' 'completion sh' 'completion bash extra'; do
    read -r -a words <<<"$c"
    run oshbx "$BATS_TEST_TMPDIR" "${words[@]}"
    assert_failure
    assert_equal 1 "$status"
    assert_output --partial 'usage: oshbx'
  done
}
@test "command-interface: The host side is bash (An old bash): oshbx stops before it reads its libraries, and the message says which bash it needs" {
  local version min
  # /bin/bash comes from the system, so its version can lag.
  min="$(sed -n 's/^BASH_MIN=//p' "$OSHBX")"
  version="$(/bin/bash -c 'echo $((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1]))')"
  ((version < ${min%%.*} * 100 + ${min#*.})) || skip "/bin/bash is $(/bin/bash -c 'echo "$BASH_VERSION"')"
  run /bin/bash "$OSHBX" --version
  assert_failure
  assert_equal 1 "$status"
  assert_output "ERROR: oshbx needs bash ${min} or newer, and this is bash $(/bin/bash -c 'echo "$BASH_VERSION"')"
  assert_not_called 'openshell'
}

@test "command-interface: Command set (help beside a directory of that name): oshbx help prints the usage and doesn't take help as the directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  mkdir -p -- "$d/help"
  forget_calls
  run oshbx "$d" help
  assert_success
  assert_line -n 0 --partial 'usage: oshbx [--with PATH]... [dir]'
  assert_not_called 'openshell sandbox exec'
  assert_not_called 'openshell sandbox create'
}

@test "command-interface: A harness that is off (A harness that is off): oshbx codex with codex off says so, names oshbx plugins enable codex, prints the usage and exits with 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj >/dev/null
  printf 'harness=opencode\n' >>"$OSHBX_CFG/config"
  stub_harness codex codex
  plugins_off codex
  forget_calls
  run oshbx "$d" codex
  assert_failure
  assert_equal 1 "$status"
  assert_line "ERROR: codex is a harness that is off: run 'oshbx plugins enable codex'"
  assert_output --partial 'usage: oshbx'
  assert_not_called 'openshell sandbox exec'
}

@test "command-interface: A harness that is off (A plugin that is no harness): oshbx mise with mise on and no directory of that name says that it starts no session" {
  local d="$BATS_TEST_TMPDIR/proj"
  two_agents proj >/dev/null
  plugins_on mise
  forget_calls
  run oshbx "$d" mise
  assert_failure
  assert_equal 1 "$status"
  assert_line 'ERROR: mise is on and starts no session: a session starts with a harness'
  assert_output --partial 'usage: oshbx'
  assert_not_called 'openshell sandbox exec'
}

@test "command-interface: A word that isn't a command or a harness is a directory (A word that is no command): oshbx pul says that pul is no command of oshbx, prints the usage and exits with 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  forget_calls
  run oshbx "$d" pul
  assert_failure
  assert_equal 1 "$status"
  assert_line 'ERROR: pul is no command of oshbx'
  assert_output --partial 'usage: oshbx'
  assert_not_called 'openshell sandbox exec'
}

@test "command-interface: Usage (The option of discard): oshbx discard --state forgets the sandbox with its saved state, and prints no usage" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  use_bundled plugin docker
  saved_state proj
  forget_calls
  run oshbx "$d" discard --state
  assert_success
  refute_output --partial 'usage:'
  assert_not_exists "$OSHBX_STATE_DIR/$(sb_name "$d").state"
  assert_line --partial '==> discarded: the next oshbx starts'
}
