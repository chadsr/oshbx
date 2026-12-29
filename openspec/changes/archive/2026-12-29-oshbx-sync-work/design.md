# Design

## Context

See proposal.md for the motivation.
What the code does today, in the four places this change touches:

- The script that runs in the sandbox answers `unsynced` with the tree of the worktree
  and `HEAD` (`lib/oshbx/sandbox.sh`).
  `unsynced()` (`lib/oshbx/lifecycle.sh`) compares the two lines with the base tree and the host head of the last sync.
  A stash or a commit on another branch changes neither line.
  The push makes the checkout with `git init`.
  That way `refs/heads` in the sandbox contains the branch of the host and the branches of the agent alone.
- `snap` already knows a checkout whose history doesn't descend from the host head.
  It bundles `HEAD` whole, and `keep_tree` (`lib/oshbx/pull.sh`) fetches that bundle
  before it keeps the tree under a ref.
- The fast-forward guard of a pull checks `MERGE_HEAD`, `CHERRY_PICK_HEAD` and `REVERT_HEAD` one by one,
  where `index_free` in the same file knows `REBASE_HEAD`.
- In a rebase that stopped, `git rev-parse --abbrev-ref HEAD` prints `HEAD`,
  and a `git reset` there moves that detached `HEAD` and leaves the branch alone.
  A launch on a detached `HEAD` records `HEAD` as the branch (`lib/oshbx/sync.sh`),
  so a rebase that stops with `HEAD` still at the commit of launch satisfies the guard today.

## Goals / Non-Goals

**Goals:**

- The commands that delete treat a stash or an unmerged branch like a tree that differs, and say what they found.
- The ref of `discard` is a commit, so `git log` and `git show` work on it.
- The fast-forward guard refuses a stopped rebase and its message names it.

**Non-Goals:**

- Bringing a stash or another branch to the host with `pull`, which "A stash stays in the sandbox" in `pull` rules out.
- Saving a stash or another branch at `discard`.
- A flag that forgets a sandbox whatever it contains.

## Decisions

**The script lists, and `unsynced()` compares the first two lines alone.**
`unsynced` prints `git stash list` and the branches of `refs/heads` not merged into `HEAD`
(`git for-each-ref --no-merged HEAD`) after its two lines.
`unsynced()` keeps its comparison of the two lines and treats any further line as work.
It leaves the lines in a global, and the message of each command that deletes appends them with the sentence
that `oshbx pull` doesn't bring them.
Alternative: a second command of the script, called only when the two lines match.
It saves a round trip, and the check reads in one place.

**A commit under the ref of `discard` whenever the `HEAD` of the checkout is known.**
After the index-pack, `keep_tree` takes the parent of the commit from `FETCH_HEAD` once the bundle is fetched.
Else it takes it from the host head of the state, which is the `HEAD` of the checkout when no bundle came.
`git cat-file -e` guards the parent, and the tree alone remains the fallback.
`git commit-tree` runs with `-c user.name=oshbx -c user.email=oshbx@invalid -c commit.gpgsign=false`.
The commit doesn't need an identity of the user, and nothing is signed.
Alternative: a parent only when a bundle came, the fix the backlog names.
Then `git show` fails on the common discard, edits without a commit.
The 19 tests of discard hold, since `<ref>:<path>` resolves through a commit as it does through a tree.

**The guard reads `REBASE_HEAD` as `index_free` does.**
One condition more, and "a merge or a rebase is in progress" in the message.
Alternative: calling `index_free` there.
It also refuses unmerged index entries, a case this guard never refused.

**The hint says to commit first.**
The message becomes "Commits kept in `<ref>`: `git merge <ref>` once the changes applied here are committed."
Alternative: `git stash -u` before the merge, whose `pop` fails on a file the agent added.

## Risks / Trade-offs

- [The agent leaves a branch unmerged in the sandbox,
  and `pull` doesn't bring it.] → The message gives the branch and says so.
  `docs/src/sync.md` says it under its limits.
  The user merges the branch in the sandbox, or runs `oshbx discard`, which doesn't save it.
- [`prune` and the automatic replacement keep more sandboxes than before] → that is the work the change protects,
  and each message says what it found.
- [The `HEAD` of the checkout is gone from the repository of the host.
  That happens after a hard reset and a `git gc`.] → `git cat-file -e` falls back to the tree alone, as today.
- [A host in a stopped rebase on an attached branch] → the guard already refuses it.
  The message alone improves.

## Migration Plan

None.
No record of the state changes, and nothing to deploy or roll back.
