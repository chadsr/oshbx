# pull Specification (Delta)

## Purpose

What comes back from the sandbox: its commits and its uncommitted edits,
merged onto the host's working tree as a three-way merge in git's own way, with the tree that was sent in as the base.

## ADDED Requirements

### Requirement: Nothing to pull

oshbx SHALL say that there is nothing to pull, and change nothing, when there is no state file and no sandbox,
when nothing was pushed into the sandbox, or when its tree and its commit are as they were left.

#### Scenario: Nothing was pushed

- **WHEN** `oshbx pull` runs for a sandbox nothing was pushed into
- **THEN** oshbx says `nothing to pull` and nothing changes

#### Scenario: No change in the sandbox

- **WHEN** the tree and the commit of the sandbox are those of the last sync
- **THEN** oshbx says `nothing to pull` and nothing changes

#### Scenario: No sandbox

- **WHEN** `oshbx pull` runs without a state file and no sandbox exists
- **THEN** oshbx says there is nothing to pull

### Requirement: A three-way merge in git's own way

The tree of the sandbox SHALL be merged onto the working tree of the host as a three-way merge in git's own way,
with the tree that was sent in as the base.
This needs git 2.38 or newer.
It SHALL make no difference whether the repository is in the SHA-1 or in the SHA-256 object format of git.

#### Scenario: An old git

- **WHEN** the git of the host cannot write a tree with `git merge-tree`
- **THEN** oshbx says that the pull needs git 2.38 or newer, and applies nothing

#### Scenario: Git 2.38 and 2.39

- **WHEN** the git of the host writes a tree with `git merge-tree` but knows no `--merge-base`,
  and no commit identity is set
- **THEN** the work comes back as with a newer git

#### Scenario: A repository in the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format
- **THEN** the work comes back as in any other: an edit uncommitted, a clash in the index

### Requirement: A checkout in another object format

A pull SHALL pull nothing from a checkout that is in another object format than the repository on the host,
since none of its ids is known there.
It SHALL say that the work of the sandbox cannot be read, and that `oshbx discard` forgets it.
Nothing SHALL be applied, and the state file SHALL stay as it is.

#### Scenario: The repository was made anew

- **WHEN** the repository on the host was made anew in another object format, and `oshbx pull` runs
- **THEN** nothing is pulled, and oshbx says that the work of the sandbox cannot be read

### Requirement: A file only the host changed stays

A file only the host changed since the push SHALL stay as the host has it.
A rename SHALL be followed: the host's edits are carried to the new path.

#### Scenario: Only the host edited it

- **WHEN** the host edited a file after the push and the sandbox did not touch it
- **THEN** the file stays as the host has it

#### Scenario: A rename

- **WHEN** the sandbox moved a file the host had edited after the push
- **THEN** the file is at its new path with the edit of the host

### Requirement: Edits come back uncommitted

The edits of the agent SHALL come back as uncommitted changes on the working tree of the host.
A submodule SHALL count as its files, read by a git of its own as on the host:
an edit below it SHALL come back into the working tree of the host's submodule, uncommitted.
A repository left inside the checkout, cloned by the agent or without a commit yet, SHALL be read the same way,
and its files SHALL come back as plain files.

#### Scenario: An edit without a commit

- **WHEN** the agent edited a file and did not commit it
- **THEN** the working tree of the host holds the edit, uncommitted

#### Scenario: A submodule

- **WHEN** the agent edited a file under a submodule, added one or deleted one, and did not commit it
- **THEN** the working tree of the host's submodule holds the edit, the new file or the deletion, uncommitted

#### Scenario: A repository cloned inside the checkout

- **WHEN** the agent cloned a repository inside the checkout, or made one without a commit, and edited a file in it
- **THEN** the working tree of the host holds the files of that repository as plain files, the edit included

### Requirement: A clean filter

A file that goes through a clean filter on the host, as one of git-lfs does, SHALL be carried as it is on disk,
for the sandbox has no filter.
An edit the sandbox made to such a file SHALL NOT be merged: the file of the host stays as it is,
the path becomes a conflict to resolve whose other version is in stage 3, and oshbx says so.
A file the sandbox added behind a filter goes through, and a deletion by the sandbox goes through as any other.

#### Scenario: A file behind a filter

- **WHEN** the agent edited a file that goes through a clean filter on the host
- **THEN** the file of the host is untouched, oshbx names the path as kept, stage 3 holds the version of the sandbox,
  and the pull after the conflict is resolved has nothing left to pull

### Requirement: A change of type, and a name with a space

A pull SHALL apply a change of type, a file that became a link or a directory that became a file,
and SHALL carry a path with a space in its name.

#### Scenario: A directory became a file

- **WHEN** the sandbox replaced a directory with a file
- **THEN** the working tree of the host holds the file

#### Scenario: A path with a space

- **WHEN** the sandbox added a file whose path holds a space
- **THEN** the file is on the host under that path

### Requirement: What cannot be written is refused by name

Before anything is written, a pull SHALL refuse, naming the path and the way out,
when the host's index holds a submodule that is not checked out, at any depth, and the sandbox made a file under it,
when a path to write is left out by a sparse checkout on the host,
when a file the host ignores is in the way of one the sandbox added,
or when a directory the sandbox made a file of still holds files the merge does not delete.
The state SHALL be unchanged and the pull offered again.

#### Scenario: A submodule that is not checked out here

- **WHEN** the host's index holds a submodule whose directory holds no repository, and the sandbox made a file under it
- **THEN** oshbx applies nothing, names the path,
  and says to take the submodule out of the index here or to drop the work of the sandbox with `oshbx discard`

#### Scenario: A sparse checkout

- **WHEN** a path to write is left out by a sparse checkout on the host
- **THEN** oshbx applies nothing, names the path, and says to run `git sparse-checkout disable`

#### Scenario: An ignored file in the way

- **WHEN** the sandbox added a file where the host has one that git ignores
- **THEN** oshbx applies nothing, names the file, and says to move it away or to add it to the repository

#### Scenario: A directory that is not emptied

- **WHEN** the sandbox made a file of a directory that still holds, on the host, files the merge does not delete
- **THEN** oshbx applies nothing, names the directory and the files, and says to move them out

### Requirement: A branch without a commit

When the sandbox is on a branch without a commit,
oshbx SHALL treat every file of its tree as work that is not committed: the tree SHALL come back as uncommitted changes,
no commit SHALL be fast-forwarded, and `oshbx discard` SHALL be able to keep it.

#### Scenario: An orphan branch

- **WHEN** the sandbox is on a branch without a commit and the agent edited a file
- **THEN** the edit comes back uncommitted, and the branch of the host keeps its commit

### Requirement: The commits of the sandbox fast-forward the branch

The commits of the sandbox SHALL fast-forward the branch of the host only
when they descend from the host's commit at launch,
the host is on the same branch at that commit or at the commit of the sandbox, no merge,
cherry-pick or revert is in progress on the host, and no file is both staged and modified.

#### Scenario: A commit on the branch

- **WHEN** the agent committed on the branch it started from
- **THEN** the branch of the host is fast-forwarded to that commit

#### Scenario: The host made its own commit

- **WHEN** the branch of the host moved since the push
- **THEN** the branch is not fast-forwarded, and the changes arrive uncommitted

### Requirement: A fast-forward leaves what was staged in the working tree

A pull that fast-forwards SHALL unstage what the host had staged.
It stays in the working tree.

#### Scenario: A file only staged

- **WHEN** the host staged a file and the sandbox committed on the branch
- **THEN** the branch is fast-forwarded and the staged change stays in the working tree, unstaged

### Requirement: Commits that cannot fast-forward wait on a ref

Commits that cannot fast-forward the branch SHALL be kept under `refs/oshbx-sync/<sandbox>`,
with the commit as a suffix when that ref already holds other commits.
Their changes SHALL still come back as uncommitted edits, and oshbx SHALL name the ref for a `git merge`.

#### Scenario: A merge in progress on the host

- **WHEN** the host is in a merge of its own and the sandbox committed
- **THEN** no reset ends the merge of the host, and the commits of the sandbox are kept under the ref

#### Scenario: A commit on another branch

- **WHEN** the agent committed on a branch it switched to
- **THEN** the branch of the host keeps its commit, and the commits of the sandbox are kept under the ref

### Requirement: The host's commits are kept

A pull SHALL never move the branch of the host back.
When the commits of the sandbox wait on the ref, the next pull SHALL go on from the same base.

#### Scenario: Parked commits

- **WHEN** a pull kept the commits of the sandbox on the ref and the agent commits again
- **THEN** the next pull brings the new commit, and the branch of the host keeps its own

### Requirement: Not on top of the pushed commit

When the commit of the sandbox does not descend from the commit of the host at launch, because of a reset,
a checkout or an amended commit there, oshbx SHALL apply nothing.
It SHALL name the two ways out: `oshbx pull --force` and `oshbx discard`.

#### Scenario: A reset in the sandbox

- **WHEN** the checkout of the sandbox is at a commit that replaced the pushed one
- **THEN** oshbx applies nothing and names the two ways out

### Requirement: Forced pull

`oshbx pull --force` SHALL apply the tree of a checkout that is not on top of the pushed commit,
with the same protection as any pull, and keep its commits under the ref.

#### Scenario: Forced

- **WHEN** `oshbx pull --force` runs for a checkout that was reset in the sandbox
- **THEN** its tree is applied and its commits are kept under `refs/oshbx-sync/<sandbox>`

### Requirement: Every version is kept before anything is written

Before a pull writes anything, every version SHALL be kept in the repository of the host under refs with a reflog:
`refs/oshbx-sync/<sandbox>.host` for the working tree before the pull, `.sandbox` for the tree of the sandbox,
and `.merged` for what the pull means to write.

#### Scenario: A pull that writes

- **WHEN** a pull applies changes
- **THEN** the three refs hold those trees, and the trees of an earlier pull stay reachable through the reflog

### Requirement: What was written is checked

After the merge is written, oshbx SHALL check that every path it wrote holds what the merge meant to write.
A path that does not SHALL stop the pull: the state is unchanged and the work is offered again.

#### Scenario: Something wrote a file meanwhile

- **WHEN** a file does not hold what the merge meant to write after the pull wrote it
- **THEN** oshbx names the file, the state stays, and the next pull offers the work again

### Requirement: Ignored paths are not pulled

A path the host ignores SHALL NOT be pulled, and oshbx SHALL list it as `not pulled (ignored here)`.
A path under a submodule or a repository of its own is left to the rules of that repository.
A path the sandbox committed arrives, tracked, ignored on the host or not.

#### Scenario: Added and ignored

- **WHEN** the agent added a file whose name the host ignores
- **THEN** the file is not pulled, it is listed, and the rest of the pull goes through

#### Scenario: A submodule is there

- **WHEN** the agent added a file the host ignores,
  and the host's checkout holds a submodule whose name starts with the name of that file's directory
- **THEN** the file is not pulled, it is listed, and the rest of the pull goes through

#### Scenario: Committed in the sandbox

- **WHEN** the agent committed a file whose name the host ignores
- **THEN** the file arrives with the commit, tracked

#### Scenario: The host has a file of that name

- **WHEN** the host has an ignored file and the sandbox added a file of that name
- **THEN** the file of the host stays as it is

### Requirement: A rename onto an ignored name is refused

When the sandbox moved a file to a name the host ignores, oshbx SHALL apply nothing,
since pulling it would drop the file of the host.
The message SHALL name the two ways out.

#### Scenario: Refused

- **WHEN** the sandbox moved a file the host had not committed to an ignored name
- **THEN** oshbx applies nothing, the old file keeps the work of the host, and the two ways out are named

### Requirement: The state after a pull

A pull that applied its changes SHALL record the tree of the sandbox as the base of the next pull,
in the state file and under a ref in the sandbox.

#### Scenario: The same tree again

- **WHEN** a pull applies changes and the agent changes nothing more
- **THEN** the next pull has nothing to pull

### Requirement: A stash stays in the sandbox

Stashes, and commits on a branch the agent switched away from, SHALL stay in the sandbox: the host does not get them.

#### Scenario: A stashed edit

- **WHEN** the agent stashed an edit to a file the host had not committed
- **THEN** the file stays as the host has it, is listed as a conflict, and the pull counts as done

### Requirement: The sandbox must be there

A pull SHALL start the sandbox.
When the sandbox or its checkout is gone, oshbx SHALL say so, empty the state file and keep it,
and count the pull as done.

#### Scenario: Gone

- **WHEN** the sandbox no longer exists when a pull runs
- **THEN** oshbx says that its unsynced changes are lost, and the state file is emptied and kept

#### Scenario: The checkout is gone

- **WHEN** the checkout of the sandbox no longer holds the repository
- **THEN** oshbx says so and the state file is emptied and kept, so that the next push goes in
