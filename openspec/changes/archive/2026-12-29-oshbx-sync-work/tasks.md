# Tasks

## 1. A pull doesn't fast-forward over a stopped rebase (#3)

- [x] 1.1 Write
  `pull: The commits of the sandbox fast-forward the branch (A rebase in progress on the host): no reset moves the HEAD of the rebase`
  in `tests/pull.bats`: a launch on a detached `HEAD`, then a rebase of the host that stops with `HEAD` still at the
  commit of launch, then `oshbx pull`.
  Assert `REBASE_HEAD` is still there, `HEAD` is the commit of launch and the output says `rebase`.
  Verify it fails first: `bats -f 'A rebase in progress' tests/pull.bats`.
- [x] 1.2 Add `! git rev-parse -q --verify REBASE_HEAD` to the fast-forward guard of `lib/oshbx/pull.sh`,
  next to `MERGE_HEAD`, and "a merge or a rebase is in progress" in its message.
  Update the assertion at `tests/pull.bats:255`.
  Verify: the test of 1.1 and `bats -f 'fast-forward' tests/pull.bats` pass.
- [x] 1.3 In `docs/src/sync.md`: "without a merge or rebase of your own" at `:108`,
  and one clause saying that the fast-forward leaves what was staged unstaged.
  Verify: `vale docs/src/sync.md` and `rumdl check docs/src/sync.md`.

## 2. The hint before the merge (#4)

- [x] 2.1 Write
  `pull: Commits that can't fast-forward wait on a ref (The hint before the merge): the message says to commit the applied changes`
  in `tests/pull.bats`, on the setup of the test at `:241`.
  Assert the ref and the sentence about committing the applied changes.
  Verify it fails first: `bats -f 'The hint before the merge' tests/pull.bats`.
- [x] 2.2 Make the message at `lib/oshbx/pull.sh:844-846` say "Commits kept in `<ref>`:
  `git merge <ref>` once the changes applied here are committed."
  Verify: the test of 2.1, `tests/pull.bats:241` and `bats -f 'wait on a ref' tests/pull.bats` pass.

## 3. `discard` keeps the commits (#2)

- [x] 3.1 Write
  `sandbox-lifecycle: Discard keeps the commits (The commits of the sandbox): the ref is a commit whose parent is the last commit of the sandbox`
  in `tests/sandbox-lifecycle.bats`: the agent commits, `oshbx discard`, then `git rev-parse "<ref>^"` is the last
  commit of the sandbox and `git log -1 --format=%s "<ref>^"` its message.
  Verify it fails first: `bats -f 'The commits of the sandbox' tests/sandbox-lifecycle.bats`.
- [x] 3.2 In `keep_tree` (`lib/oshbx/pull.sh`), after the index-pack:
  the parent from `FETCH_HEAD` once the bundle is fetched.
  Else it comes from the host head of the state.
  `git cat-file -e` guards it, and `git commit-tree` runs with the three `-c` of the design.
  The tree alone remains the fallback.
  Verify: the test of 3.1 and `bats -f 'Discard' tests/sandbox-lifecycle.bats tests/pull-recovery.bats` pass,
  the 19 included.
- [x] 3.3 `docs/src/commands.md:18` says "Forget the sandbox,
  keeping unpulled changes under a git ref and what the plugins saved in it."
  Verify: `vale docs/src/commands.md` and `rumdl check docs/src/commands.md`.

## 4. A stash or an unmerged branch is unsynced work (#1)

- [x] 4.1 Write three tests: `sandbox-lifecycle: Not replaced with unsynced work (A stash)`
  and `(A branch not merged)` in `tests/sandbox-lifecycle.bats`.
  Both use the setup of its scenario "Unsynced work"
  (the agent stashes, or commits on a branch and switches back, then `oshbx rebuild`).
  The third test is `sandbox-lifecycle: Prune (Unsynced work): a stash keeps the sandbox and is named`.
  Assert the exit status, that the sandbox is still there, the name of the stash or the branch.
  Also assert that the message says `oshbx pull` doesn't bring it.
  Verify they fail first: `bats -f 'A stash|A branch not merged|Prune \(Unsynced work\)' tests/sandbox-lifecycle.bats`.
- [x] 4.2 The `unsynced` command of the script (`lib/oshbx/sandbox.sh:136-139`) prints `git stash list`
  and `git for-each-ref --no-merged HEAD --format='%(refname:short)' refs/heads` after its two lines.
  `unsynced()` (`lib/oshbx/lifecycle.sh:175-180`) compares the two lines alone and keeps the rest in a global.
  The messages at `lifecycle.sh:205-206` and `sync.sh:449-450` append the lines and say
  that `oshbx pull` doesn't bring them.
  Verify: the tests of 4.1 and `bats -f 'unsynced|Prune|Not replaced' tests/sandbox-lifecycle.bats` pass.
- [x] 4.3 In `docs/src/sync.md`, under the limits:
  a stash or a branch the agent didn't merge keeps the sandbox from being replaced.
  The sandbox isn't rebuilt or pruned either.
  `oshbx pull` doesn't bring the stash or the branch, and `oshbx discard` doesn't save it.
  Read `skills/oshbx-config/SKILL.md:39-40,142` and `docs/src/troubleshooting.md:44`, which are still correct.
  Verify: `vale docs/src/sync.md skills/oshbx-config/SKILL.md` and `rumdl check` on the same two files.

## 5. The backlog and the gates

- [x] 5.1 In `oshbx-backlog.md`, remove #1, #2, #3 and #4 and the two lines of "Docs only" they close.
  Verify: `grep -c '#1 ·\|#2 ·\|#3 ·\|#4 ·\|fast-forward unstages\|Remove the sandbox' oshbx-backlog.md` prints 0.
- [x] 5.2 `openspec validate oshbx-sync-work --strict` passes, `make test` is green,
  and `hk check --all` passes for the files of the change: `vale`, `rumdl check`, `shellcheck`,
  `shfmt -d` and `editorconfig-checker` on each file of the change.
