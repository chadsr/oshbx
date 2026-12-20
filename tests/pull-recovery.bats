#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# Parallel bats tests ignore SIGINT, and a test here sends it.
export BATS_NO_PARALLELIZE_WITHIN_FILE=true

interrupted_pull() {
  local d="$1"
  echo agent >>"$(sb "$d")/a"
  PATH="$(state_unwritable_after_apply "$d"):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'offers them again'
  rmdir "$OSHBX_STATE_DIR/$(sb_name "$d").env.tmp"
}

@test "pull-recovery: An interrupted pull is finished by the next one (Something is missing): the pull goes on from where the first one stopped and brings what is missing" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a z
  seq 12 >"$d/z"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  echo agent >>"$(sb "$d")/z"
  PATH="$(state_unwritable_after_apply "$d"):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'offers them again'
  rmdir "$OSHBX_STATE_DIR/$(sb_name "$d").env.tmp"
  name="$(sb_name "$d")"
  # Simulate a crash before the write of z, followed by a local host edit on z.
  git -C "$d" show "refs/oshbx-sync/$name.host:z" >"$d/z"
  sed_i 's/^5$/five/' "$d/z"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'state file updated'
  assert_equal "$(printf 'a\nagent')" "$(cat "$d/a")"
  assert_equal "$(printf '%s\n' 1 2 3 4 five 6 7 8 9 10 11 12 agent)" "$(cat "$d/z")"
  assert_not_exists "$OSHBX_STATE_DIR/$name.conflicts"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: An interrupted pull is finished by the next one (The agent went on): the next pull fits what came later onto what the interrupted pull had written" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a
  interrupted_pull "$d"
  name="$(sb_name "$d")"
  echo more >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'state file updated'
  assert_equal "$(printf 'a\nagent\nmore')" "$(cat "$d/a")"
  assert_not_exists "$OSHBX_STATE_DIR/$name.conflicts"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: An interrupted pull is finished by the next one (An unedited file written wrong): oshbx detects the mismatch and keeps the state" {
  local d="$BATS_TEST_TMPDIR/proj" bin="$BATS_TEST_TMPDIR/bin" real state
  project proj a b
  interrupted_pull "$d"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  echo agent >>"$(sb "$d")/b"
  mkdir -p -- "$bin"
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n"%s" "$@" || exit\n[[ "${3:-} ${4:-}" == "apply --whitespace=nowarn" ]] && printf "tampered\\n" >"%s/b"\nexit 0\n' \
    "$real" "$d" >"$bin/git"
  chmod +x "$bin/git"
  PATH="$bin:$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'ERROR: not as the merge meant to write them'
  assert_output --partial 'them meanwhile): b.'
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "pull-recovery: An interrupted pull is finished by the next one (An edit made in between): the file stays as the user has it, the state stays, and nothing of the pull is applied" {
  local d="$BATS_TEST_TMPDIR/proj" name state
  project proj a
  interrupted_pull "$d"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  name="$(sb_name "$d")"
  echo new >"$(sb "$d")/z"
  echo mine >"$d/a"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied'
  assert_output --partial "Yours from before the pull: refs/oshbx-sync/$name.host"
  assert_equal mine "$(cat "$d/a")"
  assert_not_exists "$d/z"
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "pull-recovery: An interrupted pull is finished by the next one (No tree to go on from): oshbx warns and merges onto the working tree as it is now" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  printf 'pulling=1\n' >"$OSHBX_STATE_DIR/$(sb_name "$d").conflicts"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'WARNING: the interrupted pull left no tree to go on from; merging on the working tree as it is now'
  assert_file_contains "$d/a" agent
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: The index could not be written (A locked index): oshbx says the conflicts are not recorded yet, the state is kept, and the next pull records them" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo host >"$d/a"
  oshbx "$d" push
  echo host2 >"$d/a"
  echo agent >"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  PATH="$(git_locking_index):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'git could not write its index'
  assert_file_contains "$d/a" host2
  assert_file_contains "$d/a" agent
  assert_equal ' M a' "$(git -C "$d" status --short)"
  rm -f -- "$d/.git/index.lock"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'fast-forward main to'
  assert_output --partial 'CONFLICT (content)'
  refute_output --partial 'not in the index'
  assert_equal 'UU a' "$(git -C "$d" status --short)"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'to resolve from the last pull'
  git -C "$d" checkout --ours -- a && git -C "$d" reset -q -- a
  run oshbx "$d" pull
  assert_success
}

@test "pull-recovery: The index could not be written (The next pull goes on): an undone conflict git could not record is recorded then, and resolves as any" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo mine >>"$d/a"
  oshbx "$d" push
  git -C "$(sb "$d")" checkout -- a
  PATH="$(git_locking_index):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'git could not write its index'
  assert_file_contains "$d/a" mine
  rm -f -- "$d/.git/index.lock"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone)'
  assert_equal 'UU a' "$(git -C "$d" status --short)"
  git -C "$d" checkout --ours -- a && git -C "$d" reset -q -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: The index could not be written (What it added is named): oshbx names the files it added, and the next pull goes on without stopping on them" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  echo new >"$(sb "$d")/n"
  PATH="$(state_unwritable_after_apply "$d"):$PATH" run oshbx "$d" pull
  assert_failure
  assert_line --partial 'A n'
  assert_file_exists "$d/n"
  rmdir "$OSHBX_STATE_DIR/$(sb_name "$d").env.tmp"
  run oshbx "$d" pull
  assert_success
  assert_file_exists "$d/n"
  assert_output --partial 'state file updated'
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: The state file before the merge (Unwritable): nothing is pulled, the state is kept, and oshbx says the work is still in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  echo agent >>"$(sb "$d")/a"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  mkdir "$OSHBX_STATE_DIR/$(sb_name "$d").env.tmp"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cannot write the state file'
  assert_output --partial 'the work is still in'
  assert_file_not_contains "$d/a" agent
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "pull-recovery: The state file after the merge (Unwritable at the end): the changes stay applied, and the next pull offers them again" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  echo agent >>"$(sb "$d")/a"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  PATH="$(state_unwritable_after_apply "$d"):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the changes are applied, but the old state remains and offers them again'
  assert_file_contains "$d/a" agent
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  rmdir "$OSHBX_STATE_DIR/$(sb_name "$d").env.tmp"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'state file updated'
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: A write that stopped is put back (An error): git apply stops on an error: the files are back as they were, the state is kept, and the next pull applies them" {
  local d="$BATS_TEST_TMPDIR/proj" state
  [[ $(id -u) != 0 ]] || skip "root"
  project proj a sub/c out/z
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  echo agent >>"$(sb "$d")/sub/c"
  rm "$(sb "$d")/out/z"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  # The check flag of git apply passes, then apply fails on sub/c after deleting out/z.
  chmod a-w "$d/sub"
  run oshbx "$d" pull
  chmod u+w "$d/sub"
  assert_failure
  assert_output --partial 'git apply stopped on an error'
  assert_output --partial 'back as they were'
  refute_line --partial 'rm: cannot remove'
  assert_file_not_contains "$d/a" agent
  assert_file_not_contains "$d/sub/c" agent
  assert_file_exists "$d/out/z"
  assert_equal "$(printf 'out/z\n')" "$(cat "$d/out/z")"
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  assert_not_exists "$d/out/z"
}

@test "pull-recovery: A write that stopped is put back (Killed midway): git apply killed after it wrote some of the files: they are back, and the next pull applies them" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a z
  echo agent >>"$(sb "$d")/a"
  echo agent >>"$(sb "$d")/z"
  echo new >"$(sb "$d")/n"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  PATH="$(git_apply_killed_after_first_file "$d"):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'was interrupted'
  assert_output --partial 'back as they were'
  assert_file_not_contains "$d/a" agent
  assert_not_exists "$d/n"
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  assert_not_exists "$OSHBX_STATE_DIR/$(sb_name "$d").conflicts"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  assert_file_contains "$d/z" agent
  assert_file_exists "$d/n"
}

@test "pull-recovery: Copies that cannot be put back (Not put back): oshbx names the file, says where its copy is, and the scratch folder is not removed" {
  local d="$BATS_TEST_TMPDIR/proj" copies
  project proj a z
  echo agent >>"$(sb "$d")/a"
  echo agent >>"$(sb "$d")/z"
  PATH="$(git_apply_killed_blocking "$d" a):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'not put back as they were'
  copies="${output##*Their copies from before are in }"
  copies="${copies%%$'\n'*}"
  assert_file_exists "$copies/a"
  assert_file_contains "$copies/z" z
  rm -rf -- "$copies"
}

@test "pull-recovery: What is put back, exactly (A file the apply never reached): it is not touched, and oshbx says nothing of it" {
  local d="$BATS_TEST_TMPDIR/proj" sbx bin
  project proj a z
  sbx="$(sb "$d")"
  echo agent >>"$sbx/a"
  echo agent >>"$sbx/z"
  bin="$(git_apply_stops z)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$3" != */before/z ]] || exit 1\nexec "%s" "$@"\n' "$(command -v cp)" \
    >"$bin/cp"
  chmod +x "$bin/cp"
  PATH="$bin:$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'back as they were'
  refute_output --partial 'not put back'
  assert_file_contains "$d/a" a
  assert_file_not_contains "$d/a" agent
  assert_equal z "$(cat "$d/z")"
}

@test "pull-recovery: What is put back, exactly (A link set to point elsewhere): the link points where it did before the pull" {
  local d="$BATS_TEST_TMPDIR/proj" sbx inode
  project proj a b z
  sbx="$(sb "$d")"
  # Give a and b identical content so that the symlink target alone distinguishes them.
  printf 'same\n' >"$d/a"
  printf 'same\n' >"$d/b"
  ln -s a "$d/l"
  git -C "$d" add a b l
  git -C "$d" commit -qm "host: l is a link"
  oshbx "$d" push
  rm -- "$sbx/l"
  ln -s b "$sbx/l"
  echo agent >>"$sbx/a"
  echo agent >>"$sbx/z"
  inode="$(file_inode "$d/z")"
  PATH="$(git_apply_stops z):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'back as they were'
  assert_equal a "$(readlink -- "$d/l")"
  assert_equal same "$(cat "$d/a")"
  assert_equal "$inode" "$(file_inode "$d/z")"
}

@test "pull-recovery: What is put back, exactly (A directory that was to become a file): the directory is back as it was" {
  local d="$BATS_TEST_TMPDIR/proj" sbx
  project proj x/a z
  sbx="$(sb "$d")"
  rm -r "$sbx/x"
  echo file >"$sbx/x"
  echo agent >>"$sbx/z"
  PATH="$(git_apply_stops z):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'back as they were'
  refute_output --partial 'not put back'
  assert_file_contains "$d/x/a" x/a
  assert_file_contains "$d/z" z
}

@test "pull-recovery: What is put back, exactly (A directory put back in part): the copy of the file in it completes it" {
  local d="$BATS_TEST_TMPDIR/proj" sbx bin
  project proj x/a z
  sbx="$(sb "$d")"
  rm -r "$sbx/x"
  echo file >"$sbx/x"
  echo agent >>"$sbx/z"
  bin="$(git_apply_stops)"
  cp_drops_a "$bin"
  PATH="$bin:$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'back as they were'
  refute_output --partial 'not put back'
  assert_file_contains "$d/x/a" x/a
  assert_file_contains "$d/z" z
}

@test "pull-recovery: What is put back, exactly (A file of a directory with no copy): that file is named, and the copies that exist stay in the scratch folder" {
  local d="$BATS_TEST_TMPDIR/proj" sbx bin work
  project proj x/a z
  sbx="$(sb "$d")"
  rm -r "$sbx/x"
  echo file >"$sbx/x"
  echo agent >>"$sbx/z"
  bin="$(git_apply_stops)"
  cp_drops_a "$bin" yes
  PATH="$bin:$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'git status shows them): x x/a.'
  work="$(grep -o '[^ ]*/before' <<<"$output" | head -1)"
  assert_file_contains "$work/x/a" x/a
  assert_not_exists "$d/x/a"
  rm -rf -- "$work"
}

@test "pull-recovery: Signals while the files are written (Handled as found): INT, TERM and HUP are handled as they were before the pull" {
  local d="$BATS_TEST_TMPDIR/proj" probe="$BATS_TEST_TMPDIR/traps" tree="$BATS_TEST_TMPDIR/tree"
  project proj a
  echo agent >>"$(sb "$d")/a"
  mkdir -p -- "$tree/lib"
  {
    echo "trap 'echo caught' INT"
    cat -- "$OSHBX"
    # shellcheck disable=SC2016  # the stub runs this
    echo 'trap -p INT TERM HUP >"$probe"'
  } >"$tree/oshbx"
  ln -s "${OSHBX%/*}/lib/oshbx" "$tree/lib/oshbx"
  probe_oc() {
    # Reset SIGINT to default for non-interactive bash, which would ignore it in the background.
    (cd -- "$1" && trap - INT && probe="$probe" exec bash "$tree/oshbx" pull)
  }
  run probe_oc "$d"
  assert_success
  assert_file_contains "$d/a" agent
  assert_equal "trap -- 'echo caught' SIGINT" "$(cat -- "$probe")"
}

@test "pull-recovery: A pull at a session's exit (Deleted by an earlier pull): what an earlier pull deleted is not resurrected by a stopped pull at the session's exit" {
  local d="$BATS_TEST_TMPDIR/proj" bin="$BATS_TEST_TMPDIR/bin"
  [[ $(id -u) != 0 ]] || skip "root"
  ready proj
  printf 'a\n' >"$d/a"
  printf 'x\n' >"$d/x"
  mkdir -p -- "$d/z"
  printf 'y\n' >"$d/z/y"
  git -C "$d" add -A
  git -C "$d" commit -qm files
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  rm "$(sb "$d")/x"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo agent >>"$PWD/a"' 'echo agent >"$PWD/x"' 'echo agent >>"$PWD/z/y"' \
    "chmod a-w '$d/z'" 'exit 7'
  run oshbx "$d"
  chmod u+w "$d/z" 2>/dev/null
  assert_equal 7 "$status"
  assert_equal 2 "$(grep -c '^==> pull from' <<<"$output")"
  assert_output --partial 'git apply stopped on an error'
  assert_output --partial 'back as they were'
  [[ ! -e "$d/x" ]]
  assert_file_not_contains "$d/a" agent
  assert_file_contains "$d/z/y" y
}

@test "pull-recovery: What comes from the sandbox is checked (A link in the sync directory): oshbx reads nothing through it, applies nothing, and names the step" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  printf 'host only\n' >"$BATS_TEST_TMPDIR/host-file"
  MOCK_SYNC_LINK="$BATS_TEST_TMPDIR/host-file" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'step: not plain files in .oshbx-sync-out'
  run grep -q 'host only' <<<"$output"
  assert_failure
  run grep -q agent "$d/a"
  assert_failure
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
}

@test "pull-recovery: What comes from the sandbox is checked (An empty head): oshbx applies nothing and keeps the state" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  : >"$BATS_TEST_TMPDIR/head"
  MOCK_SYNC_HEAD="$BATS_TEST_TMPDIR/head" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'step: head'
  run grep -q agent "$d/a"
  assert_failure
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
}

@test "pull-recovery: What comes from the sandbox is checked (A path under .git): oshbx refuses it and writes nothing" {
  local d="$BATS_TEST_TMPDIR/proj" pack="$BATS_TEST_TMPDIR/worktree.pack" tree gitdir hooks blob probe=".git/hooks/oshbx-probe"
  project proj a
  echo host >>"$d/a"
  # Craft the tree via mktree because git blocks creating .git entries in a checkout.
  blob="$(echo probe | git -C "$d" hash-object -w --stdin)"
  hooks="$(printf '100644 blob %s\toshbx-probe\n' "$blob" | git -C "$d" mktree)"
  gitdir="$(printf '040000 tree %s\thooks\n' "$hooks" | git -C "$d" mktree)"
  tree="$(printf '040000 tree %s\t.git\n100644 blob %s\ta\n' "$gitdir" \
    "$(printf 'a\nagent\n' | git -C "$d" hash-object -w --stdin)" | git -C "$d" mktree)"
  git -C "$d" rev-list --objects "$tree" --not HEAD | git -C "$d" pack-objects -q --stdout >"$pack"
  echo "$tree $(git -C "$d" rev-parse HEAD)" >"$BATS_TEST_TMPDIR/head"
  MOCK_SYNC_PACK="$pack" MOCK_SYNC_HEAD="$BATS_TEST_TMPDIR/head" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied'
  assert_output --partial "${probe} is under .git, which a pull never writes"
  refute_output --partial 'state file updated'
  assert_file_contains "$d/a" host
  assert_file_not_contains "$d/a" agent
  assert_not_exists "$d/$probe"
}

@test "pull-recovery: What comes from the sandbox is checked (A head that names no tree): oshbx refuses it and writes nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  echo "1111111111111111111111111111111111111111 $(git -C "$d" rev-parse HEAD)" >"$BATS_TEST_TMPDIR/head"
  MOCK_SYNC_HEAD="$BATS_TEST_TMPDIR/head" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'step: trees'
  assert_file_not_contains "$d/a" agent
}

@test "pull-recovery: What comes from the sandbox is checked (A pack that is no pack): oshbx refuses it and writes nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  echo "not a pack" >"$BATS_TEST_TMPDIR/worktree.pack"
  MOCK_SYNC_PACK="$BATS_TEST_TMPDIR/worktree.pack" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'step: pack'
  assert_file_not_contains "$d/a" agent
}

@test "pull-recovery: What comes from the sandbox is checked (A base tree that is no tree id): oshbx pulls nothing, and names oshbx discard as the way to keep what the sandbox holds" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  sed_i 's/^base_tree=.*/base_tree=HEAD/' "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'holds no tree id'
  assert_output --partial "oshbx discard $d"
  assert_file_not_contains "$d/a" agent
}

@test "pull-recovery: What comes from the sandbox is checked (The tree of the last sync is gone): nothing is merged, and the message names the step and oshbx discard" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo uncommitted >>"$d/a"
  oshbx "$d" push
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" update-ref -d refs/oshbx-sync/base
  git -C "$(sb "$d")" gc --prune=now
  run oshbx "$d" pull
  assert_failure
  assert_output --partial '(step: snap)'
  assert_output --partial "oshbx discard $d"
  assert_file_not_contains "$d/a" agent
}

@test "pull-recovery: A sandbox that does not start (It does not start): nothing is pulled, and the message names the step" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  export MOCK_SANDBOX_START_FAIL=1
  run oshbx "$d" pull
  assert_failure
  assert_output --partial '(step: start)'
  assert_output --partial 'does not start'
  assert_file_not_contains "$d/a" agent
}

@test "pull-recovery: Never through a link (A link above a path): nothing is applied, oshbx names the link, and the file beyond the link is safe" {
  local d="$BATS_TEST_TMPDIR/proj" victim="$BATS_TEST_TMPDIR/host-file" state
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  printf 'host only\n' >"$victim"
  ln -s "$victim" "$d/d"
  git -C "$d" add d
  git -C "$d" commit -qm link
  made_sandbox "$d"
  oshbx "$d" push
  rm "$(sb "$d")/d"
  mkdir "$(sb "$d")/d"
  echo through >"$(sb "$d")/d/file"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'would be written through the link d'
  assert_output --partial 'git rm -- d'
  [[ -L "$d/d" ]]
  assert_equal 'host only' "$(cat -- "$victim")"
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "pull-recovery: Never through a link (A directory that became a link): the link arrives as a link, and nothing is written beyond it" {
  local d="$BATS_TEST_TMPDIR/proj" outside="$BATS_TEST_TMPDIR/outside"
  project proj keep
  mkdir -p -- "$d/d" "$outside"
  echo brand-new >"$d/d/notes"
  oshbx "$d" push
  rm -rf -- "$d/d"
  rm "$(sb "$d")/d/notes"
  rmdir "$(sb "$d")/d"
  ln -s "$outside" "$(sb "$d")/d"
  run oshbx "$d" pull
  assert_success
  [[ -L "$d/d" ]]
  assert_equal '' "$(ls -- "$outside")"
}

@test "pull-recovery: Nothing is written when it cannot be kept (A file inside a directory that became a file): oshbx names the file and the directory, and applies nothing" {
  local d="$BATS_TEST_TMPDIR/proj" sbx
  project proj x/a
  sbx="$(sb "$d")"
  echo new >"$d/x/new"
  oshbx "$d" push
  rm -r "$sbx/x"
  echo file >"$sbx/x"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cannot build the tree to apply'
  assert_output --partial 'x/new, kept here, is inside x, which the sandbox made a file'
  assert_file_contains "$d/x/new" new
}

@test "pull-recovery: Nothing is written when it cannot be kept (A file where the sandbox made a directory): oshbx names both, and applies nothing" {
  local d="$BATS_TEST_TMPDIR/proj" sbx
  project proj x
  sbx="$(sb "$d")"
  echo mine >>"$d/x"
  oshbx "$d" push
  rm "$sbx/x"
  mkdir "$sbx/x"
  echo file >"$sbx/x/f"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cannot build the tree to apply'
  assert_output --partial 'x, kept here, is a file where the sandbox made a directory'
  assert_file_contains "$d/x" mine
}

@test "pull-recovery: Nothing is copied aside, nothing is written (No space left): a file that cannot be copied aside: nothing is applied, the state stays, and the pull is offered again" {
  local d="$BATS_TEST_TMPDIR/proj" sbx bin state na=$'a\ex'
  project proj a "$na"
  sbx="$(sb "$d")"
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  echo agent >>"$sbx/a"
  echo agent >>"$sbx/$na"
  bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p -- "$bin"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$3" != a?x ]] || exit 1\nexec "%s" "$@"\n' "$(command -v cp)" >"$bin/cp"
  chmod +x "$bin/cp"
  PATH="$bin:$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'cannot copy a?x aside'
  refute_output --partial $'\e'
  assert_file_not_contains "$d/a" agent
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
}

@test "pull-recovery: An interrupted pull is finished by the next one (A path changed its type): the next pull goes on from where the first one stopped" {
  local d="$BATS_TEST_TMPDIR/proj" name s
  project proj a d/a d/b
  s="$(sb "$d")"
  name="$(sb_name "$d")"
  rm -rf "$s/d"
  echo agent >"$s/d"
  git -C "$d" update-ref "refs/oshbx-sync/$name.host" "$(git -C "$d" rev-parse 'HEAD^{tree}')"
  rm -rf "$d/d"
  printf 'agent\n' >"$d/d"
  printf 'pulling=1\n' >"$OSHBX_STATE_DIR/$name.conflicts"
  git -C "$d" update-ref "refs/oshbx-sync/$name.merged" "$(wt_tree "$d")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'done: state file updated'
  assert_equal agent "$(cat "$d/d")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-recovery: Copies that cannot be put back (Not put back): for an extra checkout, the copies are where the message says" {
  local d="$BATS_TEST_TMPDIR/proj" store="$BATS_TEST_TMPDIR/store" copies
  ready proj a
  harness_binary a 'true'
  oshbx "$d"
  declared_store
  oshbx "$d" push
  echo agent >>"$OSHBX_TEST_ROOT/mine-one/s.md"
  PATH="$(git_apply_killed_blocking "$store" s.md):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'not put back as they were'
  copies="${output##*Their copies from before are in }"
  copies="${copies%%$'\n'*}"
  assert_file_exists "$copies/s.md"
  assert_file_contains "$copies/s.md" spec
  rm -rf -- "${copies%/before}"
}
