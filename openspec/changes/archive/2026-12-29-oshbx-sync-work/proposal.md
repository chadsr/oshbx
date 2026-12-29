# Proposal

## Why

A stash, or a commit on a branch the agent switched away from, is lost without a word.
`pull` says `nothing to pull`, and the next replacement, `rebuild` or `prune` deletes the sandbox with the work inside.
The same family of commands has three more gaps.
A pull fast-forwards over the stopped rebase of the host.
`discard` keeps the tree of the sandbox but drops its commits and their messages.
The hint of a pull that couldn't fast-forward names a `git merge` that refuses on the changes the pull just applied.

## What Changes

- **A stash or an unmerged branch is unsynced work.**
  The check that keeps a sandbox from being replaced,
  rebuilt or pruned also lists the stashes and the branches whose commits aren't in `HEAD`.
  The message lists them.
- **A pull doesn't fast-forward over a stopped rebase.**
  The guard that knows a merge, a cherry-pick and a revert knows a rebase too, and its message says so.
- **`discard` keeps the commits with their messages.**
  The ref that `discard` keeps is a commit with the last commit of the checkout as its parent,
  so `git log` and `git show` work on it.
- **The hint of a pull that kept its commits on a ref gives the step that makes the merge work.**
  It says to commit the changes the pull applied first.
- **Docs.**
  `discard` forgets the sandbox instead of removing it.
  The page of sync says what a stash or an unmerged branch keeps,
  and that a fast-forward leaves staged changes unstaged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox-lifecycle`: "Not replaced with unsynced work" counts a stash and an unmerged branch and names them.
  "Prune" keeps such a sandbox too.
  A new requirement is "Discard keeps the commits."
- `pull`: "The commits of the sandbox fast-forward the branch" refuses a rebase in progress.
  "Commits that can't fast-forward wait on a ref" hints at the step that makes the merge work.

## Impact

- Code: the `unsynced` command of the script that runs in the sandbox (`lib/oshbx/sandbox.sh`).
  Also `unsynced()` and the messages of the commands that delete (`lib/oshbx/lifecycle.sh`, `lib/oshbx/sync.sh`).
  The fast-forward guard with its message and `keep_tree` (`lib/oshbx/pull.sh`) change too.
- Tests: `tests/sandbox-lifecycle.bats`, `tests/pull.bats`.
- Docs: `docs/src/commands.md`, `docs/src/sync.md`.
- `oshbx-backlog.md` loses #1, #2, #3, #4 and two lines of its "Docs only" list.
- Not in this change: a stash or a side branch that `discard` saves (the ref keeps `HEAD` alone).
  Also out is #5, the allowlist of `docker-mcp`, which is a design decision.
