# pull Specification

## Purpose

A pull brings the commits of the sandbox and its uncommitted edits back. oshbx merges them onto the host's working tree
as a three-way merge in git's own way.
The tree of the last push is the base.

## Requirements

### Requirement: Nothing to pull

oshbx SHALL say that there is nothing to pull, and SHALL not change anything,
when there is no state file and no sandbox.
It SHALL do the same when a push never touched the sandbox, or when its tree and commit are as the last sync left them.

#### Scenario: No push

- **WHEN** `oshbx pull` runs for a sandbox without a push
- **THEN** oshbx says `nothing to pull` and nothing changes

#### Scenario: No change in the sandbox

- **WHEN** the tree and the commit of the sandbox are those of the last sync
- **THEN** oshbx says `nothing to pull` and nothing changes

#### Scenario: No sandbox

- **WHEN** `oshbx pull` runs without a state file and no sandbox exists
- **THEN** oshbx says there is nothing to pull

### Requirement: A three-way merge in git's own way

A pull SHALL merge the tree of the sandbox onto the working tree of the host as a three-way merge in git's own way.
The tree of the last push is the base.
This needs git 2.38 or newer.
The object format of the repository, SHA-1 or SHA-256, SHALL not matter.

#### Scenario: An old git

- **WHEN** the git of the host can't write a tree with `git merge-tree`
- **THEN** oshbx says that the pull needs git 2.38 or newer, and doesn't apply anything

#### Scenario: Git 2.38 and 2.39

- **WHEN** the git of the host writes a tree with `git merge-tree` but knows no `--merge-base`,
  and no commit identity exists
- **THEN** the work comes back as with a newer git

#### Scenario: A repository in the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format
- **THEN** the work comes back as in any other: an edit uncommitted, a clash in the index

### Requirement: A checkout in another object format

A pull SHALL pull nothing from a checkout that is in another object format than the repository on the host.
The repository on the host can't read its ids.
It SHALL say that the work of the sandbox is unreadable,
and that `oshbx discard` forgets it. oshbx SHALL NOT apply anything, and the state file SHALL stay as it's.

#### Scenario: A repository made anew

- **WHEN** the host has made the repository anew in another object format, and `oshbx pull` runs
- **THEN** oshbx pulls nothing, and says that the work of the sandbox is unreadable

### Requirement: A file changed by the host alone stays

A file changed since the push by the host and not by the sandbox SHALL stay
as the host has it. oshbx SHALL follow a rename and bring the edits of the host to the new path.

#### Scenario: The host edited it alone

- **WHEN** the host edited a file after the push and the sandbox didn't change it
- **THEN** the file stays as the host has it

#### Scenario: A rename

- **WHEN** the sandbox moved a file the host had edited after the push
- **THEN** the file is at its new path with the edit of the host

### Requirement: Edits come back uncommitted

The edits of the agent SHALL come back as uncommitted changes on the working tree of the host.
A submodule SHALL count as its files, read by a git of its own as on the host.
An edit below it SHALL come back into the working tree of the host's submodule,
uncommitted. oshbx SHALL read a repository left inside the checkout, cloned by the agent or without a commit yet,
the same way.
Its files SHALL come back as plain files.

#### Scenario: An edit without a commit

- **WHEN** the agent edited a file and didn't commit it
- **THEN** the working tree of the host shows the edit, uncommitted

#### Scenario: A submodule

- **WHEN** the agent edited a file under a submodule, added one or deleted one, and didn't commit it
- **THEN** the working tree of the host's submodule shows the edit, the new file or the deletion, uncommitted

#### Scenario: A repository cloned inside the checkout

- **WHEN** the agent cloned a repository inside the checkout, or made one without a commit, and edited a file in it
- **THEN** the working tree of the host shows the files of that repository as plain files, the edit included

### Requirement: A clean filter

A file that goes through a clean filter on the host, as git-lfs files do, SHALL go to the sandbox as it's on disk.
The sandbox has no filter.
A pull SHALL NOT merge an edit the sandbox made to such a file.
The file of the host stays as it's.
The path becomes a conflict to resolve whose other version is in stage 3, and oshbx says so.
A file the sandbox added behind a filter goes through, and a deletion by the sandbox goes through as any other.

#### Scenario: A file behind a filter

- **WHEN** the agent edited a file that goes through a clean filter on the host
- **THEN** the file of the host doesn't change and oshbx names the path as kept.
  Stage 3 contains the version of the sandbox,
  and the pull after the resolution of the conflict has nothing left to pull

### Requirement: A change of type, and a name with a space

A pull SHALL apply a change of type, a file that became a link or a directory that became a file.
It SHALL handle a path with a space in its name too.

#### Scenario: A directory became a file

- **WHEN** the sandbox replaced a directory with a file
- **THEN** the working tree of the host shows the file

#### Scenario: A path with a space

- **WHEN** the sandbox added a file whose path holds a space
- **THEN** the file is on the host under that path

### Requirement: A pull refuses a path it can't write, by name

Before a pull writes anything, it SHALL refuse a path it can't write,
and the message SHALL give the path and the way out.
The state SHALL not change, and the next pull SHALL offer the work again.

#### Scenario: A submodule that is not checked out here

- **WHEN** the host's index contains a submodule, at any depth, whose directory has no repository,
  and the sandbox made a file under it
- **THEN** oshbx doesn't apply anything.
  The message gives the path and says to take the submodule out of the index here
  or to drop the work of the sandbox with `oshbx discard`

#### Scenario: A sparse checkout

- **WHEN** a sparse checkout on the host leaves a path to write out
- **THEN** oshbx doesn't apply anything.
  The message gives the path and says to run `git sparse-checkout disable`

#### Scenario: An ignored file in the way

- **WHEN** the sandbox added a file where the host has one that git ignores
- **THEN** oshbx doesn't apply anything.
  The message gives the file and says to move it away or to add it to the repository

#### Scenario: A directory that is not emptied

- **WHEN** the sandbox made a file of a directory that still contains, on the host, files the merge doesn't delete
- **THEN** oshbx doesn't apply anything.
  The message gives the directory and the files, and says to move them out

### Requirement: A branch without a commit

When the sandbox is on a branch without a commit,
oshbx SHALL treat every file of its tree as work that is not committed.
The tree SHALL come back as uncommitted changes, no commit SHALL be fast-forwarded,
and `oshbx discard` SHALL be able to keep it.

#### Scenario: An orphan branch

- **WHEN** the sandbox is on a branch without a commit and the agent edited a file
- **THEN** the edit comes back uncommitted, and the branch of the host keeps its commit

### Requirement: The commits of the sandbox fast-forward the branch

The commits of the sandbox SHALL fast-forward the branch of the host when they descend from the host's commit at launch.
The host SHALL be on the same branch at that commit or at the commit of the sandbox.
The host SHALL have no merge, rebase, cherry-pick or revert in progress, and no file both staged and modified.

#### Scenario: A commit on the branch

- **WHEN** the agent committed on the branch it started from
- **THEN** the branch of the host is fast-forwarded to that commit

#### Scenario: The host made its own commit

- **WHEN** the branch of the host moved since the push
- **THEN** the branch isn't fast-forwarded, and the changes arrive uncommitted

#### Scenario: A rebase in progress on the host

- **WHEN** the host is in a rebase of its own that stopped and the sandbox committed
- **THEN** no reset moves the `HEAD` of the rebase, and the commits of the sandbox wait under the ref

### Requirement: A fast-forward leaves the staged changes in the working tree

A pull that fast-forwards SHALL unstage what the host had staged.
It stays in the working tree.

#### Scenario: A staged file

- **WHEN** the host staged a file and the sandbox committed on the branch
- **THEN** the branch is fast-forwarded and the staged change stays in the working tree, unstaged

### Requirement: Commits that can't fast-forward wait on a ref

Commits that can't fast-forward the branch SHALL wait under `refs/oshbx-sync/<sandbox>`,
with the commit as a suffix when that ref already contains other commits.
Their changes SHALL still come back as uncommitted edits. oshbx SHALL name the ref for a `git merge`
and say to commit the applied changes first.

#### Scenario: A merge in progress on the host

- **WHEN** the host is in a merge of its own and the sandbox committed
- **THEN** no reset ends the merge of the host, and the commits of the sandbox wait under the ref

#### Scenario: A commit on another branch

- **WHEN** the agent committed on a branch it switched to
- **THEN** the branch of the host keeps its commit, and the commits of the sandbox wait under the ref

#### Scenario: The hint before the merge

- **WHEN** the commits of the sandbox wait under the ref and their changes came back uncommitted
- **THEN** the message gives the ref and says to commit the applied changes before the `git merge`

### Requirement: The host keeps its commits

A pull SHALL never move the branch of the host back.
When the commits of the sandbox wait on the ref, the next pull SHALL go on from the same base.

#### Scenario: Parked commits

- **WHEN** a pull kept the commits of the sandbox on the ref and the agent commits again
- **THEN** the next pull brings the new commit, and the branch of the host keeps its own

### Requirement: Not on top of the pushed commit

When the commit of the sandbox doesn't descend from the commit of the host at launch, oshbx SHALL NOT apply anything.
That is the case after a reset, a checkout or an amended commit there.
It SHALL name the two ways out: `oshbx pull --force` and `oshbx discard`.

#### Scenario: A reset in the sandbox

- **WHEN** the checkout of the sandbox is at a commit that replaced the pushed one
- **THEN** oshbx doesn't apply anything and names the two ways out

### Requirement: Forced pull

`oshbx pull --force` SHALL apply the tree of a checkout that is not on top of the pushed commit,
with the same protection as any pull.
It SHALL keep its commits under the ref.

#### Scenario: Forced

- **WHEN** `oshbx pull --force` runs for a checkout that was reset in the sandbox
- **THEN** oshbx applies its tree and keeps its commits under `refs/oshbx-sync/<sandbox>`

### Requirement: oshbx keeps every version before a pull writes anything

Before a pull writes anything, oshbx SHALL keep every version in the repository of the host under refs with a reflog.
`refs/oshbx-sync/<sandbox>.host` is for the working tree before the pull, and `.sandbox` for the tree of the sandbox.
`.merged` is for what the pull means to write.

#### Scenario: A pull that writes

- **WHEN** a pull applies changes
- **THEN** the three refs contain those trees, and oshbx can still reach the trees of an earlier pull through the reflog

### Requirement: oshbx checks what it wrote

After a pull writes the merge, oshbx SHALL check that every path it wrote contains what the merge meant to write.
A path that doesn't SHALL stop the pull: the state doesn't change and the next pull offers the work again.

#### Scenario: Something wrote a file meanwhile

- **WHEN** a file doesn't hold what the merge meant to write after the pull wrote it
- **THEN** oshbx names the file, the state stays, and the next pull offers the work again

### Requirement: Ignored paths aren't pulled

A pull SHALL NOT write a path the host ignores, and oshbx SHALL list it as `not pulled (ignored here)`.
The rules of a submodule, or of a repository of its own, apply to a path under it.
A path the sandbox committed arrives, tracked, ignored on the host, or not.
A path a push sent is ignored in the sandbox too, so a pull SHALL bring nothing of it back and SHALL NOT list it.

#### Scenario: Added and ignored

- **WHEN** the agent added a file whose name the host ignores
- **THEN** the file is listed and not pulled, and the rest of the pull goes through

#### Scenario: A submodule is there

- **WHEN** the agent added a file the host ignores.
- **AND** the host's checkout contains a submodule whose name starts with the name of that file's directory
- **THEN** the file is listed and not pulled, and the rest of the pull goes through

#### Scenario: Committed in the sandbox

- **WHEN** the agent committed a file whose name the host ignores
- **THEN** the file arrives with the commit, tracked

#### Scenario: The host has a file of that name

- **WHEN** the host has an ignored file and the sandbox added a file of that name
- **THEN** the file of the host stays as it's

#### Scenario: A path a push sent

- **WHEN** a push sent an ignored path and the agent edited it in the sandbox
- **THEN** the pull brings nothing of the edit back, lists nothing of the path, and the file of the host stays as it's

### Requirement: oshbx refuses a rename onto an ignored name

When the sandbox moved a file to a name the host ignores, oshbx SHALL NOT apply anything,
since pulling it would drop the file of the host.
The message SHALL name the two ways out.

#### Scenario: Refused

- **WHEN** the sandbox moved a file the host had not committed to an ignored name
- **THEN** oshbx doesn't apply anything, the old file keeps the work of the host, and the message gives the two ways out

### Requirement: The state after a pull

A pull that applied its changes SHALL record the tree of the sandbox as the base of the next pull.
It records it in the state file and under a ref in the sandbox.

#### Scenario: The same tree again

- **WHEN** a pull applies changes and the agent changes nothing more
- **THEN** the next pull has nothing to pull

### Requirement: A stash stays in the sandbox

Stashes, and commits on a branch the agent switched away from, SHALL stay in the sandbox: the host doesn't get them.

#### Scenario: A stashed edit

- **WHEN** the agent stashed an edit to a file the host had not committed
- **THEN** the file stays as the host has it, oshbx lists it as a conflict, and the pull counts as done

### Requirement: The sandbox must be there

A pull SHALL start the sandbox.
When the sandbox or its checkout no longer exists, oshbx SHALL say so, empty the state file and keep it,
and count the pull as done.

#### Scenario: Gone

- **WHEN** the sandbox no longer exists when a pull runs
- **THEN** oshbx says that the sandbox lost its unsynced changes.
  It empties the state file and keeps it

#### Scenario: The checkout no longer exists

- **WHEN** the checkout of the sandbox no longer contains the repository
- **THEN** oshbx says so and then empties the state file and keeps it, so that the next push goes in
