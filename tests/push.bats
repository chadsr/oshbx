#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

@test "push: What goes in — A deleted file — a file deleted on the host since the last commit is deleted in the sandbox too" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a a2
  echo untracked >"$d/u"
  rm "$d/a"
  echo edit >>"$d/a2"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$(sb "$d")/a"
  assert_file_exists "$(sb "$d")/u"
  assert_file_contains "$(sb "$d")/a2" edit
  assert_equal "$(wt_tree "$d")" "$(wt_tree "$(sb "$d")")"
}

@test "push: What goes in — A staged rename — the old path is gone from the sandbox and the new path is there" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  git -C "$d" mv a c
  run oshbx "$d" push
  assert_success
  assert_file_not_exists "$(sb "$d")/a"
  assert_file_exists "$(sb "$d")/c"
}

@test "push: Commits go in as a bundle — A new commit on the host — the push uploads a bundle that carries it, and the checkout is at that commit" {
  local d="$BATS_TEST_TMPDIR/proj" head
  project proj a
  echo more >>"$d/a"
  git -C "$d" commit -qam more
  head="$(git -C "$d" rev-parse HEAD)"
  run git -C "$(sb "$d")" cat-file -e "${head}^{commit}"
  assert_failure
  run oshbx "$d" push
  assert_success
  run grep "^openshell sandbox upload $(sb_name "$d") .*repo.bundle /sandbox/.oshbx-sync --no-git-ignore$" "$MOCK_LOG"
  assert_success
  assert_equal "$head" "$(git -C "$(sb "$d")" rev-parse HEAD)"
  assert_file_contains "$(sb "$d")/a" more
  run tail -n 1 "$MOCK_LOG"
  assert_output "openshell sandbox stop $(sb_name "$d")"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_not_called 'openshell sandbox upload .*repo\.bundle'
  echo more2 >>"$d/a"
  git -C "$d" commit -qam more2
  oshbx "$d" push
  git -C "$d" reset -q --hard "$head"
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_not_called 'openshell sandbox upload .*repo\.bundle'
}

@test "push: The checkout is made anew — Untracked files in the sandbox — once its work is forgotten, what the agent left untracked is gone after the push" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo agent >"$(sb "$d")/left-behind"
  mkdir -p -- "$(sb "$d")/dir"
  echo x >"$(sb "$d")/dir/y"
  run oshbx "$d" discard
  assert_success
  run oshbx "$d" push
  assert_success
  assert_not_exists "$(sb "$d")/left-behind"
  assert_not_exists "$(sb "$d")/dir"
  assert_file_exists "$(sb "$d")/a"
}

@test "push: The checkout is made anew — A repository in the SHA-256 object format — the checkout oshbx makes is in that form, and commits go in and come back" {
  local d="$BATS_TEST_TMPDIR/proj" head
  git init -q -b main --object-format=sha256 "$d"
  git -C "$d" commit -q --allow-empty -m init
  printf 'a\n' >"$d/a"
  git -C "$d" add a
  git -C "$d" commit -qm a
  made_sandbox "$d"
  run oshbx "$d" push
  assert_success
  assert_equal sha256 "$(git -C "$(sb "$d")" rev-parse --show-object-format)"
  assert_equal "$(git -C "$d" rev-parse HEAD)" "$(git -C "$(sb "$d")" rev-parse HEAD)"
  assert_matches "$(state_of "$d" base_tree)" '^[0-9a-f]{64}$'
  echo agent >>"$(sb "$d")/a"
  git -C "$(sb "$d")" commit -qam agent
  head="$(git -C "$(sb "$d")" rev-parse HEAD)"
  assert_matches "$head" '^[0-9a-f]{64}$'
  run oshbx "$d" pull
  assert_success
  assert_equal "$head" "$(git -C "$d" rev-parse HEAD)"
  assert_file_contains "$d/a" agent
  echo host >>"$d/a"
  git -C "$d" commit -qam host
  forget_calls
  run oshbx "$d" push
  assert_success
  assert_file_contains "$(sb "$d")/a" host
  run grep "^openshell sandbox upload $(sb_name "$d") .*repo.bundle /sandbox/.oshbx-sync --no-git-ignore$" "$MOCK_LOG"
  assert_success
}

@test "push: The checkout is made anew — A checkout in another object format — the push makes it anew, in the object format of the repository" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  oshbx "$d" push
  rm -rf -- "$d/.git"
  git init -q -b main --object-format=sha256 "$d"
  git -C "$d" add -A
  git -C "$d" commit -qm again
  echo agent >>"$(sb "$d")/a"
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'the checkout in the sandbox is in the sha1 object format and the repository on the host in the'
  assert_output --partial 'sha256 form, so its work cannot be pulled'
  assert_output --partial 'not pushing: the pull failed'
  assert_output --partial "oshbx discard $d"
  assert_not_called 'openshell sandbox upload'
  assert_file_contains "$(sb "$d")/a" agent
  run oshbx "$d" discard
  assert_success
  assert_output --partial 'its tree cannot be read; it is not kept'
  run oshbx "$d" push
  assert_success
  assert_equal sha256 "$(git -C "$(sb "$d")" rev-parse --show-object-format)"
  assert_equal "$(git -C "$d" rev-parse HEAD)" "$(git -C "$(sb "$d")" rev-parse HEAD)"
  assert_file_exists "$(sb "$d")/a"
}

@test "push: Submodules go in as plain files — A submodule — the sandbox holds it as plain files, and no .git is inside" {
  local d="$BATS_TEST_TMPDIR/proj" sub="$BATS_TEST_TMPDIR/sub"
  git init -q -b main "$sub"
  echo file >"$sub/f"
  git -C "$sub" add f
  git -C "$sub" commit -qm init
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  git -C "$d" -c protocol.file.allow=always submodule add -q "$sub" sub >/dev/null 2>&1
  git -C "$d" commit -qm submodule
  made_sandbox "$d"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$(sb "$d")/sub/f"
  assert_not_exists "$(sb "$d")/sub/.git"
}

@test "push: A push pulls first — Unresolved conflicts — the push stops and says to resolve them first" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo brand-new >"$d/notes"
  oshbx "$d" push
  rm "$(sb "$d")/notes"
  forget_calls
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'CONFLICT (undone)'
  assert_output --partial 'not pushing: resolve the conflicts of the pull first'
  assert_not_called 'openshell sandbox upload'
  assert_file_contains "$d/notes" brand-new
  run tail -n 1 "$MOCK_LOG"
  assert_output "openshell sandbox stop $(sb_name "$d")"
}

@test "push: The state is emptied before the upload — A push that fails after its pull — the state file is empty, and the push can be run again" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  state="$OSHBX_STATE_DIR/$(sb_name "$d").env"
  echo agent >>"$(sb "$d")/a"
  MOCK_TREE_SAY=not-a-tree-id run oshbx "$d" push
  assert_failure
  assert_file_contains "$d/a" agent
  assert_equal 'base_tree=' "$(grep '^base_tree=' "$state")"
  run oshbx "$d" push
  assert_success
  assert_output --partial 'pushed: main'
  grep -qx "base_tree=$(wt_tree "$d")" "$state"
}

@test "push: An empty checkout is not uploaded — No files — no upload is made, and an edit the agent makes still comes back" {
  local d="$BATS_TEST_TMPDIR/proj"
  git init -q -b main "$d"
  git -C "$d" commit -q --allow-empty -m init
  made_sandbox "$d"
  run oshbx "$d" push
  assert_success
  assert_output --partial 'pushed: main'
  run grep '^openshell sandbox upload' "$MOCK_LOG"
  assert_success
  refute_output --partial "/upload/proj /sandbox "
  printf 'new\n' >"$(sb "$d")/new"
  run oshbx "$d" pull
  assert_success
  assert_file_exists "$d/new"
}

@test "push: The tree that was pushed is recorded — Not a tree id — oshbx stops, names the reason, and the state file holds no tree" {
  local d="$BATS_TEST_TMPDIR/proj" state
  project proj a
  state="$OSHBX_STATE_DIR/$(sb_name "$d").env"
  export MOCK_TREE_SAY=not-a-tree-id
  run oshbx "$d" push
  assert_failure
  assert_output --partial "cannot read the tree of $(sb_name "$d")"
  grep -qx 'base_tree=' "$state"
}

@test "push: What goes in — A detached HEAD — the checkout in the sandbox is detached at the same commit, and a commit of the agent moves the HEAD of the host" {
  local d="$BATS_TEST_TMPDIR/proj" s head
  project proj a
  s="$(sb "$d")"
  git -C "$d" checkout -q --detach
  run oshbx "$d" push
  assert_success
  assert_output --partial "(HEAD at $(git -C "$d" rev-parse HEAD))"
  [[ -z "$(git -C "$s" symbolic-ref -q HEAD)" ]]
  head="$(git -C "$d" rev-parse HEAD)"
  echo agent >>"$s/a"
  git -C "$s" commit -qam agent
  run oshbx "$d" pull
  assert_success
  assert_output --partial "fast-forward HEAD to"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$(git -C "$s" rev-parse HEAD)" && "$(git -C "$d" rev-parse HEAD)" != "$head" ]]
  [[ -z "$(git -C "$d" symbolic-ref -q HEAD)" ]]
  assert_file_contains "$d/a" agent
}

@test "push: What the upload left out is named — Files left out — the push warns and names the file" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo more >>"$d/b"
  MOCK_UPLOAD_SKIP=b run oshbx "$d" push
  assert_success
  assert_output --partial 'does not hold these as they are here (the upload left them out or changed them)'
  assert_line '  b'
}

@test "push: What the upload left out is named — All carried — the push says nothing of it" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  run oshbx "$d" push
  assert_success
  refute_output --partial 'does not hold these'
}

@test "push: What the upload left out is named — A tree new to the host — files left out are named all the same" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a b
  echo more >>"$d/b"
  echo new >"$d/c"
  MOCK_UPLOAD_SKIP=c run oshbx "$d" push
  assert_success
  assert_output --partial 'does not hold these as they are here'
  assert_line '  c'
  refute_output --partial fatal
}

@test "push: The git identity goes along — Both set — the checkout in the sandbox names the same user as the host" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  git -C "$d" config user.name "Some One"
  git -C "$d" config user.email "some@one.example"
  run oshbx "$d" push
  assert_success
  assert_equal 'Some One' "$(git -C "$(sb "$d")" config user.name)"
  assert_equal 'some@one.example' "$(git -C "$(sb "$d")" config user.email)"
}

@test "push: The state after a push — After the upload — the state file names the branch, the commit and the tree that went in" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo uncommitted >>"$d/a"
  run oshbx "$d" push
  assert_success
  assert_equal "main $(git -C "$d" rev-parse HEAD) $(wt_tree "$(sb "$d")")" \
    "$(state_of "$d" branch) $(state_of "$d" host_head) $(state_of "$d" base_tree)"
  assert_equal "$d" "$(state_of "$d" dir)"
  assert_equal /sandbox/proj "$(state_of "$d" target)"
}

@test "push: The sandbox must start — Gone — the push stops, the state is cleared, and oshbx says to run oshbx <dir> again" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  echo x >>"$d/a"
  oshbx "$d" push
  rm "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'is gone: its unsynced changes are lost'
  assert_output --partial "run 'oshbx $d' to create it again"
  assert_equal '' "$(state_of "$d" base_tree)"
  assert_file_exists "$OSHBX_STATE_DIR/$(sb_name "$d").env"
}

@test "push: The sandbox must start — Cannot be read — oshbx names that, and does not call the sandbox gone" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  export MOCK_SANDBOX_GET_FAIL=boom
  run oshbx "$d" push
  assert_failure
  assert_output --partial 'cannot read sandbox'
  assert_output --partial boom
  refute_output --partial 'gone'
}

@test "push: Submodules go in as plain files — A repository cloned inside the checkout — its files go in, without its .git, though git cannot upload a file of it" {
  local d="$BATS_TEST_TMPDIR/proj" s
  project proj a
  s="$(sb "$d")"
  git init -q -b main "$d/nested"
  printf 'x\n' >"$d/nested/x"
  python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$d/nested/.git/fsmonitor--daemon.ipc"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$s/nested/x"
  assert_not_exists "$s/nested/.git"
  assert_not_called 'openshell sandbox exec .* oshbx subs'
}

@test "push: What goes in — A link to a directory — the link arrives as a link, and nothing of where it points goes in" {
  local d="$BATS_TEST_TMPDIR/proj" s outside="$BATS_TEST_TMPDIR/outside"
  project proj a
  s="$(sb "$d")"
  mkdir -p -- "$outside"
  printf 'secret\n' >"$outside/keep"
  ln -s "$outside" "$d/elsewhere"
  run oshbx "$d" push
  assert_success
  [[ -L "$s/elsewhere" ]]
  assert_equal "$outside" "$(readlink -- "$s/elsewhere")"
  refute_output --partial 'does not hold these as they are here'
}

@test "push: What goes in — An ignored file stays home — the file is not in the sandbox after the push" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf 'ignored\n' >"$d/.gitignore"
  printf 'secret\n' >"$d/ignored"
  run oshbx "$d" push
  assert_success
  assert_file_exists "$(sb "$d")/.gitignore"
  assert_not_exists "$(sb "$d")/ignored"
}

@test "push: What goes in — A file behind a filter — the push does not count it as left out, and warns of nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  project proj a
  printf '*.f filter=dummy\n' >"$d/.gitattributes"
  printf 'hello\n' >"$d/x.f"
  git -C "$d" config filter.dummy.clean 'sed s/hello/HI/'
  git -C "$d" add -A
  git -C "$d" commit -qm filter
  run oshbx "$d" push
  assert_success
  assert_file_contains "$(sb "$d")/x.f" hello
  refute_output --partial 'does not hold these as they are here'
}

@test "push: Host tool isolation — openshell and jq run from / during push, and relative up/down paths still resolve" {
  local d="$BATS_TEST_TMPDIR/proj" bin="$BATS_TEST_TMPDIR/bin" trace="$BATS_TEST_TMPDIR/pwds" real_jq
  ready proj a
  declared_store
  printf 'rel\n' >"$d/rel"
  write_plugin relhook <<'PLUGIN'
relhook_push_post() {
  sx -- mkdir -p /sandbox/.rel-up
  up rel /sandbox/.rel-up --no-git-ignore
  down /sandbox/.rel-up/rel .rel-down
}
PLUGIN
  mkdir -p -- "$bin"
  real_jq="$(command -v jq)"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "openshell %%s\\n" "$PWD" >>%q\n' "$trace"
    printf 'exec %q "$@"\n' "$TESTS_DIR/bin/openshell"
  } >"$bin/openshell"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "jq %%s\\n" "$PWD" >>%q\n' "$trace"
    printf 'exec %q "$@"\n' "$real_jq"
  } >"$bin/jq"
  chmod +x "$bin/openshell" "$bin/jq"
  export PATH="$bin:$PATH"
  run oshbx "$d" push
  assert_success
  assert_file_contains "$trace" '^openshell /$'
  assert_file_contains "$trace" '^jq /$'
  run grep -vE '^(openshell|jq) /$' "$trace"
  assert_failure
  assert_file_contains "$OSHBX_TEST_ROOT/.rel-up/rel" rel
  assert_file_contains "$d/.rel-down" rel
}
