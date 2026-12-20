#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

@test "pull-conflicts: A clash in a file (Both edited the same lines): the file gets conflict markers, the index records the conflict, and the pull counts as done" {
  local d="$BATS_TEST_TMPDIR/proj" rejected
  project proj a
  seq 7 >"$(sb "$d")/a"
  seq 7 >"$d/a"
  sed_i 's/^4$/agent/' "$(sb "$d")/a"
  sed_i 's/^4$/host/' "$d/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (content): Merge conflict in a'
  assert_output --partial '1 to resolve'
  assert_file_contains "$d/a" '<<<<<<<'
  assert_file_contains "$d/a" '>>>>>>>'
  assert_file_contains "$d/a" host
  assert_file_contains "$d/a" agent
  assert_equal 'UU a' "$(git -C "$d" status --short)"
  assert_equal host "$(git -C "$d" show :2:a | sed -n 4p)"
  assert_equal agent "$(git -C "$d" show :3:a | sed -n 4p)"
  assert_not_exists "$d/a.rej"
  shopt -s nullglob
  rejected=("$OSHBX_STATE_DIR"/*.rejected-*.patch)
  assert_equal 0 "${#rejected[@]}"
  assert_equal "$(wt_tree "$(sb "$d")")" "$(state_of "$d" base_tree)"
}

@test "pull-conflicts: Uncommitted work is never undone (Deleted there, edited here): the host keeps its file, the pull lists it as CONFLICT (undone), and the other changes arrive" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo host >>"$d/b"
  oshbx "$d" push
  rm "$(sb "$d")/b" "$(sb "$d")/a"
  echo agent >"$(sb "$d")/n"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox deleted b,'
  refute_output --partial 'sandbox deleted a'
  assert_line '  keep yours:         git checkout --ours -- b && git reset -q -- b'
  assert_line "  take the sandbox's, when it deleted the file: git rm -- b"
  refute_output --partial 'checkout --theirs'
  assert_file_contains "$d/b" host
  assert_not_exists "$d/a"
  assert_file_exists "$d/n"
  assert_equal "$(printf ' D a\nUD b\n?? n')" "$(git -C "$d" status --short)"
  assert_file_not_exists "$d/b.rej"
}

@test "pull-conflicts: Uncommitted work is never undone (A clean deletion goes through): a file that held no uncommitted work of the host is deleted on the host" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  rm "$(sb "$d")/b"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'CONFLICT'
  assert_not_exists "$d/b"
  assert_equal ' D b' "$(git -C "$d" status --porcelain)"
}

@test "pull-conflicts: Uncommitted work is never undone (Set back to the committed state): the edit of the host is kept, the file whole, and it is listed as a conflict" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj c
  chmod +x "$d/c"
  oshbx "$d" push
  git -C "$(sb "$d")" stash -q
  echo agent >>"$(sb "$d")/c"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox set c back to its committed state; yours is kept'
  assert_line '  M c'
  [[ -x "$d/c" ]]
  assert_file_not_contains "$d/c" agent
  assert_equal "$(printf 'c\nagent')" "$(git -C "$d" show :3:c)"
  assert_equal 'UU c' "$(git -C "$d" status --short)"
}

@test "pull-conflicts: Uncommitted work is never undone (A file the host had untracked): a file removed from the index alone stays as the host has it, as a conflict" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a n
  git -C "$d" rm -q --cached n
  oshbx "$d" push
  rm "$(sb "$d")/n"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox deleted n, which holds work you had not committed;'
  assert_line '  D n'
  assert_file_exists "$d/n"
  assert_equal 'UD n' "$(git -C "$d" status --short)"
}

@test "pull-conflicts: Uncommitted work is never undone (Set back to the committed state): by a stash of the agent, and that conflict is resolved as any" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo mine >>"$d/a"
  oshbx "$d" push
  git -C "$(sb "$d")" checkout -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox set a back to its committed state; yours is kept'
  assert_file_contains "$d/a" mine
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'to resolve from the last pull'
  git -C "$d" checkout --ours -- a && git -C "$d" reset -q -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: Modes are kept too (Modes): the host keeps its uncommitted change of mode as a conflict, and a change the agent made itself arrives" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj b c d
  chmod +x "$d/c"
  echo host >>"$d/d"
  oshbx "$d" push
  git -C "$(sb "$d")" stash -q
  chmod +x "$(sb "$d")/b"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (undone): the sandbox set c back to its committed state; yours is kept'
  assert_output --partial 'CONFLICT (undone): the sandbox set d back to its committed state; yours is kept'
  assert_output --partial '2 to resolve'
  assert_line '  M c'
  assert_line '  M d'
  assert_line '  M b'
  [[ -x "$d/c" && -x "$d/b" ]]
  assert_file_contains "$d/d" host
  assert_equal "$(printf ' M b\nUU c\nUU d')" "$(git -C "$d" status --short)"
  assert_file_not_exists "$d/c.rej"
  assert_file_not_exists "$d/d.rej"
}

@test "pull-conflicts: Files that decide what oshbx carries (A changed gitignore): the .gitignore of the host stays, the version of the agent is in stage 3, and the file is listed as a conflict" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo cache/ >"$d/.gitignore"
  git -C "$d" add .gitignore
  git -C "$d" commit -qm ignore
  echo build/ >>"$d/.gitignore"
  oshbx "$d" push
  echo secret >>"$(sb "$d")/.gitignore"
  printf '*.bin merge=ours\n' >"$(sb "$d")/.gitattributes"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (kept yours): .gitignore decides what oshbx carries'
  assert_output --partial 'CONFLICT (kept yours): .gitattributes decides what oshbx carries'
  assert_equal "$(printf 'cache/\nbuild/\n')" "$(cat "$d/.gitignore")"
  assert_not_exists "$d/.gitattributes"
  assert_file_contains "$d/a" agent
  assert_equal "$(printf 'cache/\nbuild/\nsecret\n')" "$(git -C "$d" show :3:.gitignore)"
  assert_equal '*.bin merge=ours' "$(git -C "$d" show :3:.gitattributes)"
  git -C "$d" checkout --theirs -- .gitignore .gitattributes
  git -C "$d" add .gitignore .gitattributes
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: Conflicts are recorded (After a pull with conflicts): the conflicts file names them, and goes once they are resolved" {
  local d="$BATS_TEST_TMPDIR/proj" conflicts
  project proj a
  echo brand-new >"$d/notes"
  oshbx "$d" push
  rm "$(sb "$d")/notes"
  run oshbx "$d" pull
  assert_success
  conflicts="$OSHBX_STATE_DIR/$(sb_name "$d").conflicts"
  assert_file_exists "$conflicts"
  run tr '\0' '\n' <"$conflicts"
  assert_line --regexp --index 0 '^final=[0-9a-f]{40}$'
  assert_line --regexp --index 1 '^r=1$'
  assert_line --index 2 'notes'
  assert_equal 3 "${#lines[@]}"
  git -C "$d" checkout -q --ours -- notes
  git -C "$d" reset -q -- notes
  run oshbx "$d" pull
  assert_success
  assert_not_exists "$conflicts"
}

@test "pull-conflicts: Unresolved conflicts block (A push waits): the push refuses and names the conflict; so does a pull, and a session does not start" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  echo brand-new >"$d/notes"
  oshbx "$d" push
  rm "$(sb "$d")/notes"
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'not pushing'
  assert_output --partial 'resolve the conflicts of the pull first'
  assert_not_called 'openshell sandbox upload'
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'not pushing'
  assert_output --partial '1 to resolve from the last pull of'
  assert_line '  notes'
  run oshbx "$d" pull
  assert_failure
  assert_output --partial 'to resolve from the last pull'
  harness_binary a 'true'
  run oshbx "$d"
  assert_failure
  assert_output --partial 'to resolve from the last pull'
  assert_file_not_exists "$OSHBX_TEST_ROOT/ran"
}

@test "pull-conflicts: Unresolved conflicts block (Keeping the file goes in): once the user resolved the conflict, the push runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo brand-new >"$d/notes"
  oshbx "$d" push
  rm "$(sb "$d")/notes"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'not pushing'
  git -C "$d" checkout -q --ours -- notes
  git -C "$d" reset -q -- notes
  run oshbx "$d" push
  assert_success
  refute_output --partial 'not pushing'
  assert_file_contains "$(sb "$d")/notes" brand-new
  assert_not_exists "$OSHBX_STATE_DIR/$(sb_name "$d").conflicts"
}

@test "pull-conflicts: Resolution is detected (Keep yours): git checkout --ours and git reset on a conflicted file count as resolved" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  seq 7 >"$(sb "$d")/a"
  seq 7 >"$d/a"
  sed_i 's/^4$/agent/' "$(sb "$d")/a"
  sed_i 's/^4$/host/' "$d/a"
  oshbx "$d" pull
  run oshbx "$d" pull
  assert_failure
  assert_output --partial '1 to resolve'
  git -C "$d" checkout -q --ours -- a && git -C "$d" reset -q -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: The index is left alone when it must be (A staged version of its own): the index is left as it is, the file holds the conflict, and the message says not in the index" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo staged >"$d/a"
  git -C "$d" add a
  echo mine >"$d/a"
  oshbx "$d" push
  echo mine2 >"$d/a"
  echo agent >"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (content): Merge conflict in a'
  assert_output --partial 'not in the index (a staged version was kept, a merge of your own is in progress, or the'
  assert_output --partial 'file is inside a repository of its own): a'
  assert_equal staged "$(git -C "$d" show :a)"
  assert_file_contains "$d/a" '<<<<<<<'
  assert_line "    keep yours:         git restore --source=refs/oshbx-sync/$(sb_name "$d").host --worktree -- a"
  assert_line "    take the sandbox's: git restore --source=refs/oshbx-sync/$(sb_name "$d").sandbox --worktree -- a"
  refute_output --partial 'git checkout --'
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "1 to resolve from the last pull of $(sb_name "$d")"
  sed_i '/^<<<<<<< /,/^>>>>>>> /d' "$d/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: Resolution is detected (A kept file): the file is no conflict that is pending: the next pull runs without an edit of it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo cache/ >"$d/.gitignore"
  git -C "$d" add .gitignore
  git -C "$d" commit -qm ignore
  echo build/ >>"$d/.gitignore"
  git -C "$d" add .gitignore
  echo tmp/ >>"$d/.gitignore"
  oshbx "$d" push
  echo secret >>"$(sb "$d")/.gitignore"
  echo agent >>"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (kept yours): .gitignore decides what oshbx carries'
  assert_output --partial 'not in the index, and kept as yours, so there is nothing for you to resolve: .gitignore'
  refute_output --partial 'oshbx refuses to pull, push or start'
  assert_equal "$(printf 'cache/\nbuild/\ntmp/\n')" "$(cat "$d/.gitignore")"
  assert_equal "$(printf 'cache/\nbuild/\n')" "$(git -C "$d" show :.gitignore)"
  assert_file_contains "$d/a" agent
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: How to resolve a conflict (The hints): the output names git checkout --ours, git checkout --theirs, and the refs that hold each version" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  seq 7 >"$(sb "$d")/a"
  seq 7 >"$d/a"
  sed_i 's/^4$/agent/' "$(sb "$d")/a"
  sed_i 's/^4$/host/' "$d/a"
  run oshbx "$d" pull
  assert_success
  assert_line '  keep yours:         git checkout --ours -- a && git reset -q -- a'
  assert_line "  take the sandbox's: git checkout --theirs -- a && git add -- a"
  assert_output --partial "refs/oshbx-sync/$(sb_name "$d").host"
  assert_output --partial "refs/oshbx-sync/$(sb_name "$d").sandbox"
  refute_output --partial 'git rm --'
  refute_output --partial 'not in the index'
  git -C "$d" checkout --theirs -- a && git -C "$d" add -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_file_contains "$d/a" agent
}

@test "pull-conflicts: How to resolve a conflict (Yours deleted it): keeping yours is git rm, and taking the sandbox's is git checkout --theirs; both end the conflict" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  rm "$d/a"
  echo agent >"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_equal 'DU a' "$(git -C "$d" status --short)"
  assert_line '  keep yours, when yours deleted it: git rm -- a'
  assert_line "  take the sandbox's: git checkout --theirs -- a && git add -- a"
  refute_output --partial 'checkout --ours'
  git -C "$d" rm -q -- a
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
  assert_not_exists "$d/a"
}

@test "pull-conflicts: How to resolve a conflict (A merge of your own is in progress): a path that merge left unmerged gets no git checkout, since the stages are not the ones of oshbx" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git -C "$d" checkout -q -b theirs
  echo branch >"$d/a"
  git -C "$d" commit -qam theirs
  git -C "$d" checkout -q main
  echo main >"$d/a"
  git -C "$d" commit -qam main
  run git -C "$d" merge theirs
  assert_failure
  assert_equal 'UU a' "$(git -C "$d" status --short)"
  echo agent >"$(sb "$d")/a"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'not in the index, so git status does not list it as a conflict'
  assert_line "    take the sandbox's: git restore --source=refs/oshbx-sync/$(sb_name "$d").sandbox --worktree -- a"
  refute_output --partial 'git checkout --'
  assert_equal 'UU a' "$(git -C "$d" status --short)"
}

@test "pull-conflicts: The index is left alone when it must be (A file inside a submodule): no index is touched, the file holds both sides, and an edit resolves it" {
  local d="$BATS_TEST_TMPDIR/proj"
  sub_project proj
  echo agent >>"$(sb "$d")/sub/f"
  echo host >>"$d/sub/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (content): Merge conflict in sub/f'
  assert_output --partial 'file is inside a repository of its own): sub/f'
  assert_file_contains "$d/sub/f" '<<<<<<<'
  assert_equal '' "$(git -C "$d" ls-files -u)"
  assert_equal '' "$(git -C "$d/sub" ls-files -u)"
  assert_output --partial "git show refs/oshbx-sync/$(sb_name "$d").host:sub/f > sub/f"
  assert_output --partial "git show refs/oshbx-sync/$(sb_name "$d").sandbox:sub/f > sub/f"
  refute_output --partial 'git restore'
  run oshbx "$d" pull
  assert_failure
  assert_output --partial '1 to resolve from the last pull'
  sed_i '/^<<<<<<< /,/^>>>>>>> /d' "$d/sub/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}

@test "pull-conflicts: The index is left alone when it must be (A submodule below the top level): no index is touched there either" {
  local d="$BATS_TEST_TMPDIR/proj"
  SUB=ext/lib sub_project proj
  echo agent >>"$(sb "$d")/ext/lib/f"
  echo host >>"$d/ext/lib/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'CONFLICT (content): Merge conflict in ext/lib/f'
  assert_output --partial 'file is inside a repository of its own): ext/lib/f'
  assert_file_contains "$d/ext/lib/f" '<<<<<<<'
  assert_equal '' "$(git -C "$d" ls-files -u)"
  assert_equal '' "$(git -C "$d/ext/lib" ls-files -u)"
  run git -C "$d" ls-files -s -- ext/lib
  assert_output --regexp $'^160000 [0-9a-f]{40} 0\text/lib$'
  sed_i '/^<<<<<<< /,/^>>>>>>> /d' "$d/ext/lib/f"
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'nothing to pull'
}
