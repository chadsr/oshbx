#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# Fake git < 2.38, whose merge-tree has no write-tree flag.
old_git() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$1 $2" != "merge-tree -h" ]] || { echo "usage: git merge-tree <base-tree> <branch1> <branch2>"; exit 129; }\n' \
    >"$bin/git"
  printf 'exec "%s" "$@"\n' "$real" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}
# Fake git 2.38/2.39, which have the write-tree flag without merge-base.
mid_git() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v git)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n[[ "$1 $2" != "merge-tree -h" ]] || { echo "usage: git merge-tree [--write-tree] <branch1> <branch2>"; exit 129; }\n' \
    >"$bin/git"
  printf 'exec "%s" "$@"\n' "$real" >>"$bin/git"
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}

@test "pull: Nothing to pull (Nothing was pushed): oshbx says nothing to pull, and nothing changes" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  made_sandbox "$d"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "nothing to pull (nothing was pushed into $(sb_name "$d"))"
  assert_not_called 'openshell sandbox exec'
}

@test "pull: Nothing to pull (No change in the sandbox): oshbx says nothing to pull, and nothing changes" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  assert_equal '' "$(git -C "$d" status --porcelain)"
}

@test "pull: Nothing to pull (No sandbox): with no state file and no sandbox, oshbx says there is nothing to pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  run oshbx "$d" pull
  assert_success
  assert_output --partial "nothing to pull (no state file for $(sb_name "$d"))"
}

@test "pull: A three-way merge in git's own way (An old git): oshbx says that the pull needs git 2.38 or newer, and applies nothing" {
  local d="$BATS_TEST_TMPDIR/proj" min
  project proj a
  echo agent >>"$(sb "$d")/a"
  PATH="$(old_git):$PATH" run oshbx "$d" pull
  assert_failure
  min="$(sed -n 's/^GIT_MIN=//p' "$OSHBX")"
  assert_output --partial "oshbx pull needs git ${min} or newer"
  assert_file_not_contains "$d/a" agent
}

@test "pull: A three-way merge in git's own way (Git 2.38 and 2.39): the work comes back without a commit identity" {
  local d="$BATS_TEST_TMPDIR/proj" bin
  project proj a
  echo agent >>"$(sb "$d")/a"
  bin="$(mid_git)"
  run bash -c 'cd -- "$0" && exec env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL \
    PATH="$1:$PATH" bash "$2" pull' "$d" "$bin" "$OSHBX"
  assert_success
  assert_file_contains "$d/a" agent
  refute_output --partial 'could not merge'
}

@test "pull: A three-way merge in git's own way (A repository in the SHA-256 object format): an edit comes back uncommitted, and a clash goes into the index" {
  local d="$BATS_TEST_TMPDIR/proj" conflicts
  conflicts="$OSHBX_STATE_DIR/$(sb_name proj).conflicts"
  FORMAT=sha256 project proj a b
  seq 7 >"$(sb "$d")/a"
  seq 7 >"$d/a"
  sed_i 's/^4$/agent/' "$(sb "$d")/a"
  sed_i 's/^4$/host/' "$d/a"
  echo agent >>"$(sb "$d")/b"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (content): Merge conflict in a'
  assert_file_contains "$d/a" '<<<<<<<'
  run git -C "$d" status --short
  assert_line 'UU a'
  assert_equal agent "$(git -C "$d" show :3:a | sed -n 4p)"
  assert_file_contains "$d/b" agent
  assert_matches "$(sed -n 1p "$conflicts")" '^final=[0-9a-f]{64}$'
  git -C "$d" checkout -q --theirs -- a && git -C "$d" add a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_not_exists "$conflicts"
}

@test "pull: A checkout in another object format (The repository was made anew): nothing is pulled, and oshbx says that the work of the sandbox cannot be read" {
  local d="$BATS_TEST_TMPDIR/proj" state
  state="$OSHBX_STATE_DIR/$(sb_name "$d").env"
  project proj a
  rm -rf -- "$d/.git"
  git init -q -b main --object-format=sha256 "$d"
  git -C "$d" add -A
  git -C "$d" commit -qm again
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the checkout in the sandbox is in the sha1 object format and the repository on the host in the'
  assert_output --partial 'sha256 form, so its work cannot be pulled'
  assert_output --partial '(step: snap); nothing was pulled'
  assert_output --partial "oshbx discard $d"
  assert_file_not_contains "$d/a" agent
  assert_matches "$(sed -n 's/^base_tree=//p' "$state")" '^[0-9a-f]{40}$'
}

@test "pull: A file only the host changed stays (Only the host edited it): the file stays as the host has it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo host >>"$d/a"
  echo agent >>"$(sb "$d")/b"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" host
  assert_file_contains "$d/b" agent
}

@test "pull: A file only the host changed stays (A rename): the host's edit is carried to the path the sandbox moved the file to" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo host >>"$d/a"
  echo new >"$d/notes"
  oshbx "$d" push
  mv "$(sb "$d")/a" "$(sb "$d")/b"
  mv "$(sb "$d")/notes" "$(sb "$d")/notes2"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/b" host
  assert_file_exists "$d/notes2"
  assert_not_exists "$d/a"
  assert_not_exists "$d/notes"
}

@test "pull: Edits come back uncommitted (An edit without a commit): the working tree of the host holds the edit, uncommitted" {
  local d="$BATS_TEST_TMPDIR/proj" head
  project proj a
  echo agent >>"$(sb "$d")/a"
  head="$(git -C "$d" rev-parse HEAD)"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_equal ' M a' "$(git -C "$d" status --porcelain)"
}

@test "pull: A change of type, and a name with a space (A directory became a file): the working tree of the host holds the file" {
  local d="$BATS_TEST_TMPDIR/proj" sb
  project proj x/a
  sb="$(sb "$d")"
  rm -r "$sb/x"
  echo file >"$sb/x"
  run oshbx "$d" pull
  assert_success
  assert_equal file "$(cat "$d/x")"
  assert_not_exists "$d/x/a"
}

@test "pull: A change of type, and a name with a space (A path with a space): a file that became a link, and a file under a path with a space, arrive" {
  local d="$BATS_TEST_TMPDIR/proj" sb
  project proj a b
  sb="$(sb "$d")"
  rm "$sb/b"
  ln -s a "$sb/b"
  mkdir "$sb/x y"
  echo spaced >"$sb/x y/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'state file updated'
  [[ -L "$d/b" && -f "$d/x y/f" ]]
}

@test "pull: The commits of the sandbox fast-forward the branch (A commit on the branch): the branch of the host is fast-forwarded to that commit" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  run oshbx "$d" pull
  assert_success
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse HEAD)"
  assert_file_contains "$d/a" agent
  assert_equal '' "$(git -C "$d" status --porcelain)"
}

@test "pull: The commits of the sandbox fast-forward the branch (The host made its own commit): the branch is not fast-forwarded, and the changes arrive uncommitted" {
  local d="$BATS_TEST_TMPDIR/proj" agent host
  project proj a
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  agent="$(git -C "$(sb "$d")" rev-parse HEAD)"
  echo host >"$d/c"
  git -C "$d" add c
  git -C "$d" commit -qm "host: c"
  host="$(git -C "$d" rev-parse HEAD)"
  run oshbx "$d" pull
  assert_success
  assert_equal "$host" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$agent" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  assert_file_contains "$d/a" agent
  assert_equal ' M a' "$(git -C "$d" status --porcelain)"
}

@test "pull: A fast-forward leaves what was staged in the working tree (A file only staged): the branch is fast-forwarded and the staged change stays, unstaged" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  printf 'b1\nb2\n' >"$d/b"
  oshbx "$d" push
  printf 'staged\nb2\n' >"$d/b"
  git -C "$d" add b
  printf 'b1\nb2\nagent\n' >"$(sb "$d")/b"
  git -C "$(sb "$d")" commit -qam "agent: b"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'fast-forward main to'
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$(printf 'staged\nb2\nagent')" "$(cat "$d/b")"
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD:b)" "$(git -C "$d" rev-parse :b)"
}

@test "pull: The commits of the sandbox fast-forward the branch (A rebase in progress on the host): no reset moves the HEAD of the rebase" {
  local d="$BATS_TEST_TMPDIR/proj" head
  project proj a b
  git -C "$d" checkout -q --detach
  oshbx "$d" push
  head="$(git -C "$d" rev-parse HEAD)"
  git -C "$d" checkout -q -b side "$head~1"
  echo side >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm side
  run git -C "$d" rebase -q "$head"
  assert_failure
  printf 'a\nside\n' >"$d/a"
  git -C "$d" add a
  echo agent >>"$(sb "$d")/b"
  git -C "$(sb "$d")" commit -qam "agent: b"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'a rebase is in progress'
  assert_output --partial "git merge oshbx-sync/$(sb_name "$d")"
  run git -C "$d" rev-parse -q --verify REBASE_HEAD
  assert_success
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
}

@test "pull: Commits that cannot fast-forward wait on a ref (A merge in progress on the host): no reset ends the merge of the host, and the commits are kept under the ref" {
  local d="$BATS_TEST_TMPDIR/proj" head
  project proj a
  head="$(git -C "$d" rev-parse HEAD)"
  git -C "$d" checkout -q -b side
  echo side >>"$d/side"
  git -C "$d" add side
  git -C "$d" commit -qm side
  git -C "$d" checkout -q main
  git -C "$d" merge -q --no-ff --no-commit side
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'a merge or a rebase is in progress'
  assert_output --partial "git merge oshbx-sync/$(sb_name "$d")"
  assert_file_exists "$d/.git/MERGE_HEAD"
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
}

@test "pull: Commits that cannot fast-forward wait on a ref (A commit on another branch): the branch of the host keeps its commit, and the commits are kept under the ref" {
  local d="$BATS_TEST_TMPDIR/proj" head
  project proj a
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" checkout -qb feature
  git -C "$(sb "$d")" commit -qam "agent: a"
  head="$(git -C "$d" rev-parse HEAD)"
  run oshbx "$d" pull
  assert_success
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  run git -C "$d" rev-parse -q --verify refs/heads/feature
  assert_failure
  assert_file_contains "$d/a" agent
  assert_equal ' M a' "$(git -C "$d" status --porcelain)"
}

@test "pull: Commits that cannot fast-forward wait on a ref (The hint before the merge): the message says to commit the applied changes" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git -C "$d" checkout -q -b side
  echo side >>"$d/side"
  git -C "$d" add side
  git -C "$d" commit -qm side
  git -C "$d" checkout -q main
  git -C "$d" merge -q --no-ff --no-commit side
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "Commits kept in oshbx-sync/$(sb_name "$d")"
  assert_output --partial "git merge oshbx-sync/$(sb_name "$d") once the changes applied here are committed"
}

@test "pull: The host's commits are kept (Parked commits): the next pull goes on from the same base, and the branch keeps its own commits" {
  local d="$BATS_TEST_TMPDIR/proj" agent host
  project proj a
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam "agent: a"
  agent="$(git -C "$(sb "$d")" rev-parse HEAD)"
  echo host >"$d/c"
  git -C "$d" add c
  git -C "$d" commit -qm "host: c"
  host="$(git -C "$d" rev-parse HEAD)"
  run oshbx "$d" pull
  assert_success
  assert_equal "$host" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$agent" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  echo more >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_equal "$(printf 'a\nagent\nmore')" "$(cat "$d/a")"
  assert_equal "$host" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$agent" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  git -C "$(sb "$d")" commit -qam "agent: more"
  agent="$(git -C "$(sb "$d")" rev-parse HEAD)"
  run oshbx "$d" pull
  assert_success
  assert_equal "$agent" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  run git -C "$d" for-each-ref --format='%(refname)' "refs/oshbx-sync/$(sb_name "$d")"
  assert_output "refs/oshbx-sync/$(sb_name "$d")"
}

@test "pull: Every version is kept before anything is written (A pull that writes): three refs hold its trees, and those of an earlier pull stay reachable" {
  local d="$BATS_TEST_TMPDIR/proj" name
  project proj a b
  name="$(sb_name "$d")"
  echo one >>"$(sb "$d")/a"
  echo host >>"$d/b"
  oshbx "$d" pull
  run git -C "$d" for-each-ref --format='%(refname)' refs/oshbx-sync/
  assert_output --partial "refs/oshbx-sync/$name.host"
  assert_output --partial "refs/oshbx-sync/$name.sandbox"
  assert_output --partial "refs/oshbx-sync/$name.merged"
  assert_equal "$(git -C "$d" hash-object "$d/b")" "$(git -C "$d" rev-parse "refs/oshbx-sync/$name.host:b")"
  echo two >>"$(sb "$d")/a"
  oshbx "$d" pull
  assert_file_contains "$d/a" two
  for ref in host sandbox merged; do
    assert_equal 2 "$(wc -l <"$d/.git/logs/refs/oshbx-sync/$name.$ref" | tr -d ' ')"
  done
}

@test "pull: What was written is checked (Something wrote a file meanwhile): oshbx names the file, the state stays, and the next pull offers the work again" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo agent >>"$(sb "$d")/a"
  echo agent >>"$(sb "$d")/b"
  PATH="$(git_apply_skips "$d" a):$PATH" run oshbx "$d" pull
  assert_failure
  assert_output --partial 'ERROR: not as the merge meant to write them'
  assert_output --partial 'them meanwhile): a.'
  assert_file_not_contains "$d/a" agent
  assert_file_contains "$d/b" agent
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
}

@test "pull: Ignored paths are not pulled (Added and ignored): the file is not pulled, it is listed, and the rest goes through" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo 'build.log' >>"$d/.git/info/exclude"
  echo agent >>"$(sb "$d")/a"
  echo built >"$(sb "$d")/build.log"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'not pulled (ignored here): build.log'
  assert_file_not_exists "$d/build.log"
  assert_file_contains "$d/a" agent
}

@test "pull: Ignored paths are not pulled (Committed in the sandbox): the file arrives with the commit, tracked" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo 'build.log' >>"$d/.git/info/exclude"
  echo built >"$(sb "$d")/build.log"
  git -C "$(sb "$d")" add build.log
  git -C "$(sb "$d")" commit -qm "agent: build.log"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'not pulled'
  assert_file_contains "$d/build.log" built
  assert_equal "$(git -C "$(sb "$d")" rev-parse HEAD)" "$(git -C "$d" rev-parse HEAD)"
  assert_equal build.log "$(git -C "$d" ls-files build.log)"
}

@test "pull: Ignored paths are not pulled (The host has a file of that name): the file of the host stays as it is" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo 'build.log' >>"$d/.git/info/exclude"
  echo mine >"$d/build.log"
  echo theirs >"$(sb "$d")/build.log"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'not pulled (ignored here): build.log'
  assert_file_contains "$d/build.log" mine
}

@test "pull: Ignored paths are not pulled (A path a push sent): the edit of the sandbox is neither applied nor listed, and the file of the host is as it was" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '.env\n' >"$d/.gitignore"
  printf 'KEY=1\n' >"$d/.env"
  oshbx "$d" push --with .env
  echo agent >>"$(sb "$d")/.env"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  refute_output --partial '.env'
  assert_file_contains "$d/.env" KEY=1
  assert_file_not_contains "$d/.env" agent
}

@test "pull: A rename onto an ignored name is refused (Refused): nothing is applied, the old file keeps the work of the host, and the two ways out are named" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo mine >>"$d/a"
  oshbx "$d" push
  git -C "$(sb "$d")" mv a b
  echo agent >>"$(sb "$d")/b"
  echo b >"$d/.git/info/exclude"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'the sandbox moved a to b, which is ignored here'
  assert_output --partial 'Commit a in the sandbox, or stop ignoring b here, then pull again'
  assert_output --partial "oshbx discard $d"
  assert_file_contains "$d/a" mine
  assert_file_not_exists "$d/b"
  rm -f -- "$d/.git/info/exclude"
  run oshbx "$d" pull
  assert_success
  assert_file_not_exists "$d/a"
  assert_file_contains "$d/b" mine
  assert_file_contains "$d/b" agent
}

@test "pull: Not on top of the pushed commit (A reset in the sandbox): oshbx applies nothing and names the two ways out" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  echo host >>"$d/a"
  oshbx "$d" push
  state="$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
  git -C "$(sb "$d")" checkout -q -f --detach HEAD~1
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'not on top of'
  assert_output --partial "oshbx pull --force $d"
  assert_output --partial "oshbx discard $d"
  assert_file_contains "$d/a" host
  assert_equal "$state" "$(cat "$OSHBX_STATE_DIR/$(sb_name "$d").env")"
}

@test "pull: Forced pull (Forced): oshbx pull --force applies the tree of a checkout that was reset, and keeps its commits under the ref" {
  local d="$BATS_TEST_TMPDIR/proj" head reset
  project proj a
  oshbx "$d" push
  head="$(git -C "$d" rev-parse HEAD)"
  git -C "$(sb "$d")" checkout -q -f --detach HEAD~1
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" add a
  git -C "$(sb "$d")" commit -qm "agent: a on a reset checkout"
  reset="$(git -C "$(sb "$d")" rev-parse HEAD)"
  run oshbx "$d" pull --force
  assert_success
  assert_output --partial 'applied as asked (--force)'
  assert_file_contains "$d/a" agent
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_equal "$reset" "$(git -C "$d" rev-parse "refs/oshbx-sync/$(sb_name "$d")")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull: The state after a pull (The same tree again): once a pull applied changes and the agent changes nothing more, the next pull has nothing to pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'state file updated'
  assert_equal "$(wt_tree "$(sb "$d")")" "$(state_of "$d" base_tree)"
  assert_equal "$(state_of "$d" base_tree)" "$(git -C "$(sb "$d")" rev-parse refs/oshbx-sync/base)"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull: A stash stays in the sandbox (A stashed edit): the file stays as the host has it, is listed as a conflict, and the pull counts as done" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo host >>"$d/a"
  oshbx "$d" push
  git -C "$(sb "$d")" stash -q
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox set a back to its committed state; yours is kept'
  assert_line '  M a'
  assert_file_contains "$d/a" host
  run git -C "$(sb "$d")" stash list
  assert_success
  assert_output --partial 'stash@{0}'
  run git -C "$d" stash list
  assert_success
  assert_output ''
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
}

@test "pull: The sandbox must be there (Gone): oshbx says that its unsynced changes are lost, and the state file is emptied and kept" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >>"$(sb "$d")/a"
  rm "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'is gone: its unsynced changes are lost'
  assert_equal '' "$(state_of "$d" base_tree)"
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull (nothing was pushed into'
}

@test "pull: The sandbox must be there (The checkout is gone): oshbx says so and empties the state file, so that the next push goes in" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  state="$OSHBX_STATE_DIR/$(sb_name "$d").env"
  rm -rf -- "$(sb "$d")"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'is gone: its unsynced changes are lost'
  assert_equal '' "$(state_of "$d" base_tree)"
  assert_file_exists "$state"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$(sb "$d")/a"
}

# Inject a sandbox plugin wrapping git bundle create so a decoy ref appears before HEAD.
decoy_first() {
  write_plugin decoy </dev/null
  cat >"$OSHBX_CFG/plugins/decoy/sandbox.sh" <<'SH'
git() {
  if [ "$1 $2" = "bundle create" ] && [ "$#" = 5 ]; then
    set -- "$1" "$2" "$3" AAA "$4" "$5"
  fi
  command git "$@"
}
SH
  trust decoy
}

@test "pull: A bundle that lists another head before its HEAD: the pull goes by the HEAD that was fetched" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  decoy_first
  s="$(sb "$d")"
  echo one >>"$s/a"
  git -C "$s" commit -qam 'agent: one'
  git -C "$s" update-ref AAA HEAD
  echo two >>"$s/a"
  git -C "$s" commit -qam 'agent: two'
  run oshbx "$d" pull
  assert_success
  assert_output --partial "fast-forward main to $(git -C "$s" rev-parse HEAD)"
  assert_equal 'agent: two' "$(git -C "$d" log -1 --format=%s)"
  assert_equal "$(git -C "$s" rev-parse HEAD)" "$(state_of "$d" host_head)"
}

@test "pull: Edits come back uncommitted (A submodule): an edit, a new file and a deletion under a submodule come back into the submodule of the host, uncommitted" {
  local d="$BATS_TEST_TMPDIR/proj" s
  sub_project proj
  s="$(sb "$d")"
  echo agent >>"$s/sub/f"
  echo new >"$s/sub/new"
  rm "$s/sub/g"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/sub/f" agent
  assert_file_exists "$d/sub/new"
  assert_not_exists "$d/sub/g"
  assert_equal '' "$(git -C "$d/sub" diff --cached --name-only)"
  run git -C "$d/sub" status --short
  assert_line ' M f'
  assert_line '?? new'
  assert_line ' D g'
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull: Edits come back uncommitted (A submodule): what the rules of the submodule itself ignore does not come back" {
  local d="$BATS_TEST_TMPDIR/proj" s
  sub_project proj
  s="$(sb "$d")"
  printf '*.log\n' >"$s/sub/.gitignore"
  echo x >"$s/sub/trace.log"
  echo agent >>"$s/sub/f"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/sub/f" agent
  assert_file_exists "$d/sub/.gitignore"
  assert_not_exists "$d/sub/trace.log"
}

@test "pull: Edits come back uncommitted (A submodule): an edit under a repository left inside the checkout comes back the same way" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git init -q -b main "$d/nested"
  printf 'x\n' >"$d/nested/x"
  git -C "$d/nested" add -A
  git -C "$d/nested" commit -qm x
  oshbx "$d" push
  assert_not_exists "$s/nested/.git"
  assert_file_contains "$s/nested/x" x
  echo agent >>"$s/nested/x"
  echo agent >>"$s/nested/new"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/nested/x" agent
  assert_file_contains "$d/nested/new" agent
  assert_equal x "$(git -C "$d/nested" show HEAD:x)"
  run oshbx "$d" pull
  assert_output --partial 'nothing to pull'
}

@test "pull: Edits come back uncommitted (A repository cloned inside the checkout): its files come back as plain files, an edit included, with a commit or without one" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git init -q -b main "$s/clone"
  printf 'x\n' >"$s/clone/x"
  git -C "$s/clone" add -A
  git -C "$s/clone" commit -qm x
  git init -q -b main "$s/empty"
  printf 'y\n' >"$s/empty/y"
  echo agent >>"$s/a"
  echo agent >>"$s/clone/x"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/a" agent
  assert_file_contains "$d/clone/x" agent
  assert_file_contains "$d/empty/y" y
  assert_not_exists "$d/clone/.git"
  assert_not_exists "$d/empty/.git"
  run oshbx "$d" pull
  assert_output --partial 'nothing to pull'
}

@test "pull: What cannot be written is refused by name (A submodule that is not checked out here): nothing is applied, the path is named, and the way out works" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git -C "$d" update-index --add --cacheinfo 160000,0000000000000000000000000000000000000001,sub
  git -C "$d" commit -qm sub
  oshbx "$d" push
  mkdir -p -- "$s/sub"
  echo agent >>"$s/sub/f"
  echo agent >>"$s/a"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied: sub is a submodule that is not checked out here, and the merge would write'
  assert_output --partial "sub/f under it. Take the submodule out of the index here (git rm --cached -- sub), or drop the"
  assert_file_not_contains "$d/a" agent
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'is a submodule that is not checked out here'
  git -C "$d" rm -q --cached -- sub
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/sub/f" agent
  assert_file_contains "$d/a" agent
}

@test "pull: What cannot be written is refused by name (A sparse checkout): nothing is applied, the path is named, and the way out works" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  git -C "$d" sparse-checkout set --no-cone /a
  assert_not_exists "$d/b"
  echo agent >>"$(sb "$d")/b"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied: b is left out by the sparse checkout here'
  assert_output --partial "Run 'git sparse-checkout disable' and pull again"
  git -C "$d" sparse-checkout disable
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/b" agent
}

@test "pull: What cannot be written is refused by name (An ignored file in the way): nothing is applied, the file is named, and the way out works" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  printf 'notes\n' >"$d/.gitignore"
  git -C "$d" add .gitignore
  git -C "$d" commit -qm ignore
  oshbx "$d" push
  printf 'mine\n' >"$d/notes"
  rm "$s/.gitignore"
  printf 'agent\n' >"$s/notes"
  git -C "$s" add -A
  git -C "$s" commit -qm 'agent: notes'
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied: notes is in the way: it is ignored here'
  assert_output --partial 'it is ignored here, so it is in no tree the merge is built on'
  assert_output --partial 'Move it away, or add it to the repository, and pull again'
  assert_file_contains "$d/notes" mine
  assert_file_exists "$d/.gitignore"
  rm "$d/notes"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/notes" agent
  assert_file_exists "$d/.gitignore"
}

@test "pull: A branch without a commit (An orphan branch): the edit comes back uncommitted, and the branch of the host keeps its commit" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git -C "$s" checkout -q --orphan fresh
  echo agent >>"$s/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'done: state file updated'
  assert_file_contains "$d/a" agent
  assert_equal files "$(git -C "$d" log -1 --format=%s)"
  run git -C "$d" status --short
  assert_line ' M a'
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull: What cannot be written is refused by name (A submodule that is not checked out here): the same one below the top level" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git -C "$d" update-index --add --cacheinfo 160000,0000000000000000000000000000000000000001,ext/lib
  git -C "$d" commit -qm sub
  oshbx "$d" push
  mkdir -p -- "$s/ext/lib"
  echo agent >>"$s/ext/lib/f"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied: ext/lib is a submodule that is not checked out here, and the merge would'
  assert_output --partial "write ext/lib/f under it. Take the submodule out of the index here (git rm --cached -- ext/lib)"
  assert_not_exists "$d/ext/lib"
  git -C "$d" rm -q --cached -- ext/lib
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/ext/lib/f" agent
}

@test "pull: What cannot be written is refused by name (A directory that is not emptied): nothing is applied, the files in it are named, and the way out works" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a x/a x/b
  s="$(sb "$d")"
  printf 'x/trace.log\n' >"$d/.gitignore"
  oshbx "$d" push
  printf 'log\n' >"$d/x/trace.log"
  rm -rf -- "$s/x"
  printf 'agent\n' >"$s/x"
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'nothing was applied: x is a directory here that still holds x/trace.log after the merge,'
  assert_output --partial 'and the sandbox made a file of it. Move them out of x, and pull again'
  assert_output --partial 'the sandbox made a file of it. Move them out of x, and pull again'
  assert_file_exists "$d/x/a"
  assert_file_exists "$d/x/trace.log"
  mv -- "$d/x/trace.log" "$d/trace.log"
  run oshbx "$d" pull
  assert_success
  assert_file_contains "$d/x" agent
}

@test "pull: Ignored paths are not pulled (A submodule is there): a path that is ignored here is left out as well when its name holds the name of that submodule" {
  local d="$BATS_TEST_TMPDIR/proj"
  sub_project proj
  printf 'xsub/\n' >"$d/.git/info/exclude"
  oshbx "$d" push
  mkdir -p -- "$(sb "$d")/xsub"
  echo agent >>"$(sb "$d")/xsub/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'not pulled (ignored here): xsub/f'
  assert_not_exists "$d/xsub"
}

@test "pull: A clean filter (A file behind a filter): the edit of the sandbox is kept off the file: a conflict to resolve, with that version in stage 3" {
  local d="$BATS_TEST_TMPDIR/proj" raw
  project proj a
  printf '*.f filter=dummy\n' >"$d/.gitattributes"
  printf 'hello\n' >"$d/x.f"
  git -C "$d" config filter.dummy.clean 'sed s/hello/HI/'
  git -C "$d" add -A
  git -C "$d" commit -qm filter
  oshbx "$d" push
  assert_file_contains "$(sb "$d")/x.f" hello
  echo agent >>"$(sb "$d")/x.f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (kept yours): x.f goes through the clean filter here, which the sandbox does not have;'
  assert_output --partial "the sandbox's version is in stage 3"
  assert_file_contains "$d/x.f" hello
  assert_equal hello "$(cat -- "$d/x.f")"
  run git -C "$d" ls-files -u -- x.f
  assert_output --regexp $'100644 [0-9a-f]{40} 3\tx\.f$'
  raw="$(git -C "$d" show :3:x.f)"
  assert_equal "hello
agent" "$raw"
  git -C "$d" checkout -q --ours -- x.f
  git -C "$d" reset -q -- x.f
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull: A clean filter (A file the sandbox added behind a filter): the new file is pulled as it is in the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '* filter=dummy\n' >"$d/.gitattributes"
  git -C "$d" config filter.dummy.clean 'sed s/hello/HI/'
  git -C "$d" add .gitattributes
  git -C "$d" commit -qm filter
  oshbx "$d" push
  printf 'hello\n' >"$(sb "$d")/y.f"
  run oshbx "$d" pull
  assert_success
  assert_equal hello "$(cat -- "$d/y.f")"
  git -C "$(sb "$d")" commit --allow-empty -qm empty
  run oshbx "$d" pull
  assert_success
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}
