#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
source "$ROOT/completions/oshbx.bash"
setup() { common_setup; }

commands() { sed -n 's/^COMMANDS="\(.*\)"$/\1/p' "$OSHBX"; }

# What completes the last word of oshbx $1, sorted.
completed() {
  local -a words
  read -r -a words <<<"$1"
  COMP_WORDS=(oshbx "${words[@]}")
  [[ -n "$1" && "$1" != *" " ]] || COMP_WORDS+=("")
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  COMPREPLY=()
  _oshbx 2>/dev/null
  ((${#COMPREPLY[@]})) || return 0
  printf '%s\n' "${COMPREPLY[@]}" | LC_ALL=C sort
}

# The last word of oshbx $1 offers $2 and nothing else.
assert_offers() {
  run completed "$1"
  assert_success
  assert_output "$(printf '%s\n' "${@:2}" | LC_ALL=C sort)"
}

workdir() {
  local d="$BATS_TEST_TMPDIR/work"
  mkdir -p "$d/in/three" "$d/one" "$d/two" "$HOME/one" "$HOME/two"
  : >"$d/in/plain"
  : >"$HOME/plain"
  cd -- "$d/in"
}

assert_directories() {
  echo "oshbx $1<TAB>" # printed on failure
  assert_offers "$1 " three
  assert_offers "$1 ../" ../in ../one ../two
  # shellcheck disable=SC2088  # literal: what the script must offer
  assert_offers "$1 ~/" '~/one' '~/two'
}

@test "shell-completion: The words offered (The first word): every command, the agents, -v, --version, --with, -w and the directories, and nothing else" {
  local -a cmds
  workdir
  stub_agent claude
  stub_agent opencode
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude opencode -v --version -w --with three
  assert_offers o opencode
  assert_offers - -v --version -w --with
}

@test "shell-completion: The words offered (The word after pull): --force and the directories, and nothing else" {
  workdir
  assert_offers "pull " --force three
  assert_offers "pull --" --force
  assert_offers "pull t" three
}

@test "shell-completion: The words offered (The word after push): --with, -w and the directories, and nothing else" {
  workdir
  assert_offers "push " --with -w three
  assert_offers "push --" --with
  assert_offers "push --w" --with
  assert_offers "push -w" -w
  assert_offers "push -" --with -w
  assert_offers "push t" three
  # shellcheck disable=SC2088  # literal: what the script must offer
  assert_offers "push ~/." '~/.' '~/..' '~/.config' '~/.local'
}

@test "shell-completion: The words offered (The value of with): the script offers no word and leaves the files to the shell" {
  workdir
  # In place of readline, this keeps what the script asks of the shell.
  compopt() { printf '%s\n' "$*" >>"$BATS_TEST_TMPDIR/compopt"; }
  assert_offers "push --with "
  assert_offers "push -w e"
  assert_offers "--with "
  assert_offers "--with .env --with "
  run cat "$BATS_TEST_TMPDIR/compopt"
  assert_success
  assert_line -n 0 '-o filenames'
  assert_line -n 1 '-o default'
  # The checks don't run zsh or fish: look for the lines by which each offers the files for the value.
  run grep -F -c '{ _files; return }' "$ROOT/completions/_oshbx"
  assert_success
  assert_output 1
  run grep -F -c -- "-n '__fish_oshbx_with_value' -a '(__fish_complete_path (commandline -ct))'" \
    "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
  run grep -F -c 'function __fish_oshbx_with_value' "$ROOT/completions/oshbx.fish"
  assert_success
  assert_output 1
}

@test "shell-completion: The words offered (After a value of with): --with, -w and the directories again, and, at the start of a session, the agents" {
  workdir
  stub_agent claude
  assert_offers "--with .env " --with -w claude three
  assert_offers "-w a --with b " --with -w claude three
  assert_offers "push --with .env " --with -w three
  assert_offers "push -w a -w b " --with -w three
  # A pair changes nothing about the position: the word after it is completed as if the pair wasn't typed.
  assert_offers "--with .env claude " three
  assert_offers "push --with .env three "
  assert_offers "push --with .env ../" ../in ../one ../two
}

@test "shell-completion: The words offered (A directory word): after stop, rebuild, discard, an agent or pull --force, the directories alone" {
  workdir
  stub_agent claude
  local cmd
  for cmd in stop rebuild discard claude 'pull --force'; do assert_directories "$cmd"; done
}

@test "shell-completion: The words offered (The word after prune): --volumes alone" {
  workdir
  assert_offers "prune " --volumes
  assert_offers "prune --" --volumes
}

@test "shell-completion: The words offered (A word that takes none): nothing after setup, ls, halt, diagnose, -v, --version or prune --volumes, or once a command has its directory" {
  workdir
  stub_agent claude
  local line
  for line in 'setup ' 'ls ' 'halt ' 'diagnose ' '-v ' '--version ' 'prune --volumes ' \
    'push three ' 'pull --force three ' 'claude three ' 'three '; do
    assert_offers "$line"
  done
}

@test "shell-completion: The words offered (The word after completion): bash, zsh and fish, and nothing else" {
  local file
  assert_offers "completion " bash fish zsh
  assert_offers "completion b" bash
  assert_offers "completion bash "
  for file in oshbx.bash _oshbx oshbx.fish; do
    run grep -c 'bash zsh fish' "$ROOT/completions/$file"
    assert_success
  done
}

@test "shell-completion: Completion scripts (Every command and option is named): each of the three scripts names every command, --force, --volumes, --with, -w, -v and --version" {
  local file word i
  local -a cmds opts
  read -r -a cmds <<<"$(commands)"
  ((${#cmds[@]} > 1)) || fail "COMMANDS was not read from the entry point"
  for file in oshbx.bash _oshbx oshbx.fish; do
    # Commands in the order of the entry point, because a missing pair exposes a dropped one.
    for ((i = 0; i < ${#cmds[@]} - 1; i++)); do
      run grep -cE "(^|[^a-z-])${cmds[i]} ${cmds[i + 1]}([^a-z-]|$)" "$ROOT/completions/$file"
      assert_success
    done
    # How each script offers --force, --volumes, -v and --version.
    case $file in
    oshbx.bash) opts=('--force)' '--volumes)' '-v --version' '--with -w') ;;
    _oshbx) opts=('-- --force' '-- --volumes' '-v --version' '-- --with') ;;
    oshbx.fish) opts=('-l force' '-l volumes' '-s v -l version' '-s w -l with') ;;
    esac
    for word in "${opts[@]}"; do
      run grep -cF -- "$word" "$ROOT/completions/$file"
      assert_success
    done
  done
}

@test "shell-completion: Completion scripts (An agent linked later): an agent linked into the agents folder after the script was loaded is offered" {
  local -a cmds
  workdir
  stub_agent claude
  read -r -a cmds <<<"$(commands)"
  assert_offers "" "${cmds[@]}" claude -v --version -w --with three
  mkdir -p -- "$BATS_TEST_TMPDIR/codex"
  ln -s "$BATS_TEST_TMPDIR/codex" "$OSHBX_CFG/agents/codex"
  assert_offers "" "${cmds[@]}" claude codex -v --version -w --with three
  assert_directories codex
}
