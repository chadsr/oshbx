#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

oshbx_stdin_open() {
  local d="$1"
  shift
  (cd -- "$d" && exec 0<<<"input left open" && bash "$OSHBX" "$@")
}

@test "sandbox-calls: Calls to the OpenShell CLI (A command in the sandbox): the call passes --no-login-shell, nothing on standard input, and none of the lock descriptors" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  harness_binary a 'true'
  forget_calls
  run oshbx_stdin_open "$d"
  assert_success
  # The first push sends a bundle, since the checkout is empty.
  # The second runs `git cat-file` in the checkout and sends the range.
  run oshbx_stdin_open "$d" push
  assert_success
  run grep -E '^openshell sandbox exec --no-login-shell' "$MOCK_LOG"
  assert_success
  assert_output --partial "git -C /sandbox/proj cat-file"
  run grep -E "^openshell sandbox exec $(sb_name "$d") --workdir /sandbox/proj -- a$" "$MOCK_LOG"
  assert_success
  run grep -c '^LEAK' "$MOCK_LOG"
  assert_failure
  # Confirm the mock itself catches leaked fds and stdin.
  run bash -c 'exec 7>/dev/null; openshell sandbox get x' </dev/null
  run grep '^LEAK' "$MOCK_LOG"
  assert_success
  assert_output --partial 'LEAK: descriptor 7 is open'
  # The mock can't see standard input where there is no /proc.
  if [[ -d /proc ]]; then
    run bash -c 'openshell sandbox get x' <<<"open"
    run grep '^LEAK' "$MOCK_LOG"
    assert_success
    assert_output --partial 'LEAK: standard input is open'
  fi
}

@test "sandbox-calls: The sandbox call (An unknown command): rsh nope fails with unknown command: nope on stderr" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  write_plugin mine <<'PLUGIN'
mine_push_post() { rsh nope; }
PLUGIN
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'unknown command: nope'
  refute_output --partial 'pushed:'
}

@test "sandbox-calls: No code of the checkout runs for oshbx (A planted hook): a hook the agent planted prints nothing during a pull, which goes on" {
  local d="$BATS_TEST_TMPDIR/proj" hooks
  project proj a
  hooks="$(sb "$d")/.git/hooks"
  mkdir -p -- "$hooks"
  printf '#!/bin/sh\necho hook out\necho hook err >&2\n' >"$hooks/post-index-change"
  chmod +x "$hooks/post-index-change"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  refute_output --partial hook
  assert_file_contains "$d/a" agent
}

@test "sandbox-calls: No code of the checkout runs for oshbx (A planted diff driver or fsmonitor): neither runs during a pull" {
  local d="$BATS_TEST_TMPDIR/proj" sb
  project proj a
  sb="$(sb "$d")"
  printf '#!/bin/sh\necho ran >>"%s/planted"\n' "$sb" >"$sb/planted.sh"
  chmod +x "$sb/planted.sh"
  git -C "$sb" config diff.external "$sb/planted.sh"
  git -C "$sb" config core.fsmonitor "$sb/planted.sh"
  echo agent >>"$sb/a"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  assert_not_exists "$sb/planted"
}

@test "sandbox-calls: Output is cleaned (A name with control characters): it reaches the terminal with each control character replaced by ?" {
  local d="$BATS_TEST_TMPDIR/proj" f=$'a\e[31mx'
  project proj "$f"
  echo staged >"$d/$f"
  git -C "$d" add -- "$f"
  echo mine >"$d/$f"
  oshbx "$d" push
  echo mine2 >"$d/$f"
  echo agent >"$(sb "$d")/$f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "in progress, or the file is inside a repository of its own): a?[31mx"
  refute_output --partial $'\e'
}

@test "sandbox-calls: Output is cleaned (Any locale): what the sandbox prints in a pull reaches the terminal without tabs or control characters, whatever the locale" {
  local d="$BATS_TEST_TMPDIR/proj" loc
  project proj a
  for loc in C C.UTF-8; do
    echo "$loc" >>"$(sb "$d")/a"
    MOCK_EXEC_SAY=$'said\tthere\e[52;c;\302\233' LC_ALL=$loc run oshbx "$d" pull
    assert_success
    assert_output --partial 'said there?[52;c;?'
    [[ "$output" != *$'\e'* && "$output" != *$'\t'* && "$output" != *$'\302\233'* ]]
  done
}

@test "sandbox-calls: stderr is capped (A flood on stderr): a step that prints more than 2 MiB on stderr fails, and the pull fails instead of filling the disk" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/pull.log"
  project proj a
  echo agent >>"$(sb "$d")/a"
  # Avoid bats run. Capturing the failure output, which can be many megabytes, is slow.
  MOCK_EXEC_SAY=x MOCK_EXEC_SAY_REPEAT=2000000 oshbx "$d" pull >"$log" 2>&1 && return 1
  grep -q 'cannot read the changes' "$log"
  (($(wc -c <"$log") < 2500000))
  assert_file_not_contains "$d/a" agent
}

@test "sandbox-calls: stderr is reported (A failing step): a step that fails after printing a message on stderr: the pull fails and the message is reported" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  MOCK_EXEC_FAIL=snap run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cannot snap'
  assert_output --partial '(step: snap)'
  assert_file_not_contains "$d/a" agent
}

@test "sandbox-calls: A failed step fails the command (A step fails in a pull): the pull fails and nothing is merged onto the working tree" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  echo agent >>"$(sb "$d")/a"
  echo agent >"$(sb "$d")/n"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  MOCK_EXEC_FAIL=has-checkout run oshbx "$d" pull
  assert_failure
  assert_output --partial '(step: has-checkout)'
  assert_file_not_contains "$d/a" agent
  assert_not_exists "$d/n"
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "sandbox-calls: The sandbox's index is not touched (After a pull): the index of the sandbox is as the agent staged it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo agent >>"$(sb "$d")/a"
  echo staged >"$(sb "$d")/b"
  git -C "$(sb "$d")" add b
  run oshbx "$d" pull
  assert_success
  assert_equal "$(printf ' M a\nM  b')" "$(git -C "$(sb "$d")" status --porcelain)"
  assert_file_contains "$d/a" agent
  assert_file_contains "$d/b" staged
}

@test "sandbox-calls: Protective refs (A git gc after a push): the tree of that push is still there for the next pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo uncommitted >>"$d/a"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  run git -C "$(sb "$d")" gc --prune=now
  assert_success
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
}

@test "sandbox-calls: Protective refs (A tree handed to a pull): a git gc in the sandbox while a pull runs does not lose the tree the pull started from" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo uncommitted >>"$d/a"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  MOCK_EXEC_FAIL=anchor run oshbx "$d" pull
  assert_success
  assert_output --partial 'does not keep the tree of this pull under a ref'
  run git -C "$(sb "$d")" gc --prune=now
  assert_success
  echo more >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_equal "$(printf 'a\nuncommitted\nagent\nmore')" "$(cat "$d/a")"
}

@test "sandbox-calls: Protective refs (A ref that cannot be written): no push, pull or discard fails, and a warning says what is not protected" {
  local d="$BATS_TEST_TMPDIR/proj" name ref
  project proj a
  name="$(sb_name "$d")"
  touch "$(sb "$d")/.git/refs/oshbx-sync/base.lock" "$(sb "$d")/.git/refs/oshbx-sync/next.lock"
  echo host >>"$d/a"
  run oshbx "$d" push
  assert_success
  assert_output --partial 'this push is not kept under a ref'
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'this pull is not kept under a ref while it runs'
  assert_output --partial 'does not keep the tree of this pull under a ref'
  assert_file_contains "$d/a" agent
  echo more >>"$(sb "$d")/a"
  run oshbx "$d" discard
  assert_success
  refute_output --partial 'it is not kept'
  ref="$(git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$name.discarded-*")"
  assert_equal "$(printf 'a\nhost\nagent\nmore')" "$(git -C "$d" show "$ref:a")"
}

@test "sandbox-calls: What the sandbox prints is text (Text that is not an id): oshbx stops where it expected a tree id, and the text goes nowhere near the host's git" {
  local d="$BATS_TEST_TMPDIR/proj" marker="$BATS_TEST_TMPDIR/pwned"
  project proj a
  export MOCK_TREE_SAY="--output=$marker; \$(touch $marker)"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'cannot read the tree of'
  assert_not_exists "$marker"
  grep -qx 'base_tree=' "$OSHBX_STATE_DIR/$(sb_name "$d").env" ||
    grep -qxE 'base_tree=[0-9a-f]{40}' "$OSHBX_STATE_DIR/$(sb_name "$d").env"
}

@test "sandbox-calls: The sandbox call (A stream to a file): an archive of 3 MiB leaves the sandbox as it was written, and the step doesn't fail" {
  local d="$BATS_TEST_TMPDIR/proj" name mine="$OSHBX_TEST_ROOT/.local/share/mine" f
  ready proj
  printf 'cache /sandbox/.local/share/mine\n' | conf_plugin mine
  mkdir -p -- "$mine"
  head -c 3145728 /dev/urandom >"$mine/tools"
  oshbx "$d" push
  run oshbx "$d" pull
  assert_success
  name="$(sb_name "$d")"
  f="$(ls -- "$OSHBX_STATE_DIR/$name.state/sandbox/.local/share/mine."*.tzst)"
  cmp -- "$mine/tools" <(saved "$f" tools)
  assert_file_exists "${f}.hash"
  run grep -c 'oshbx pack /sandbox/.local/share/mine$' "$MOCK_LOG"
  assert_success
  assert_output 1
}
