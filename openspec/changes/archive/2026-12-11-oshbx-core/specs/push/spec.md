# push Specification (Delta)

## Purpose

What goes into the sandbox: the host's branch and working tree, uncommitted edits included,
made into the sandbox's checkout before an agent runs, and what oshbx records so that the work can come back.

## ADDED Requirements

### Requirement: What goes in

A push SHALL send the host's branch and working tree, uncommitted edits included.
A file deleted on the host since the last commit SHALL be deleted in the sandbox too.

#### Scenario: A deleted file

- **WHEN** the host deleted a committed file
- **THEN** the sandbox's checkout no longer holds it after the push

#### Scenario: A staged rename

- **WHEN** the host staged a rename
- **THEN** the old path is gone from the sandbox and the new path is there

#### Scenario: An ignored file stays home

- **WHEN** the host's working tree holds a file that git ignores
- **THEN** the file is not in the sandbox after the push

#### Scenario: A link to a directory

- **WHEN** the host's tree holds a link to a directory
- **THEN** it goes in as a link, and nothing of the directory it points to goes in

#### Scenario: A file behind a filter

- **WHEN** the host's tree holds a file that goes through a clean filter
- **THEN** it goes in as it is on disk, and the push does not warn about it

#### Scenario: A detached HEAD

- **WHEN** the HEAD of the host is detached
- **THEN** the checkout in the sandbox is detached at the same commit,
  and a commit of the agent moves the HEAD of the host

### Requirement: Commits go in as a bundle

When the sandbox does not hold the host's commit, the commits SHALL go in as a git bundle with what the sandbox lacks,
and the checkout SHALL be made from it.
Otherwise the checkout is made from the commit the sandbox already holds.

#### Scenario: A new commit on the host

- **WHEN** the host made a commit since the last push
- **THEN** the push uploads a bundle that carries it, and the sandbox's checkout is at that commit

### Requirement: The checkout is made anew

The sandbox's checkout SHALL be made a copy of the host's branch: checked out by force, and untracked files removed.
`.oshbx-sync-out/` SHALL be excluded from git in that checkout.
A checkout that is made anew SHALL be in the object format of the repository on the host, SHA-1 or SHA-256.

#### Scenario: Untracked files in the sandbox

- **WHEN** the agent left an untracked file in the checkout and a push runs
- **THEN** the file is gone after the push

#### Scenario: A repository in the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format
- **THEN** the checkout oshbx makes is in that form, and commits go in and come back

#### Scenario: A checkout in another object format

- **WHEN** the sandbox holds a checkout in another object format than the repository on the host
- **THEN** a push makes it anew, in the object format of the repository

### Requirement: Submodules go in as plain files

A submodule, and a repository cloned inside the checkout, SHALL go in as a plain directory,
read as a git of their own reads them: what they track, and what they ignore by their own rules.
No `.git` SHALL go in, at any depth.
The previous copy of a submodule SHALL be removed first.

#### Scenario: A submodule

- **WHEN** the host's tree holds a submodule
- **THEN** the sandbox's checkout holds it as plain files, and no `.git` is inside

#### Scenario: A repository cloned inside the checkout

- **WHEN** the host's working tree holds a repository that is cloned inside the checkout and is not tracked
- **THEN** its files go in, without its `.git`, and the push does not fail on a file git cannot upload

### Requirement: A push pulls first

A push into a sandbox that has a state file SHALL pull first.
It SHALL stop when that pull fails, or ends in conflicts that are not resolved.

#### Scenario: Unresolved conflicts

- **WHEN** the last pull left conflicts that are not resolved
- **THEN** the push stops and says to resolve them first

### Requirement: The state is emptied before the upload

The upload makes the sandbox's checkout anew.
Before it, the state file SHALL be emptied,
so that a push that fails after its pull offers no tree as the base of the next pull.

#### Scenario: A push that fails after its pull

- **WHEN** the pull before a push succeeds and a later step of the push fails
- **THEN** the state file is empty, and the push can be run again

### Requirement: An empty checkout is not uploaded

An empty checkout SHALL NOT be uploaded.
What the agent adds there comes back with the pull.

#### Scenario: No files

- **WHEN** the host's tree holds no file
- **THEN** no upload is made, and an edit the agent makes still comes back

### Requirement: The tree that was pushed is recorded

After the upload and the hooks, oshbx SHALL record as the base of the next pull the tree the sandbox reports.
It SHALL accept only a tree id.
Anything else SHALL stop oshbx, which names the reason and keeps the text out of the state.

#### Scenario: Not a tree id

- **WHEN** the sandbox prints something other than a tree id
- **THEN** oshbx stops, names the reason, and the state file holds no tree

### Requirement: What the upload left out is named

oshbx SHALL name, as a warning that never stops the push, the files the upload left out or changed: at most 20 of them,
and the number of the rest.

#### Scenario: Files left out

- **WHEN** the upload left a file out of the sandbox
- **THEN** the push warns and names the file

#### Scenario: All carried

- **WHEN** the sandbox holds every file as it is on the host
- **THEN** the push says nothing of it

#### Scenario: A tree new to the host

- **WHEN** the sandbox's tree is not one the host has, and files were left out
- **THEN** they are named all the same

### Requirement: The git identity goes along

oshbx SHALL copy the host's `user.name` and `user.email` into the sandbox's checkout, each that is set,
so that the agent's commits name the user.

#### Scenario: Both set

- **WHEN** the git configuration of the host names a user
- **THEN** the sandbox's checkout names the same user after the push

### Requirement: The state after a push

A push SHALL record in the state file the branch, the host's commit and the pushed tree.

#### Scenario: After the upload

- **WHEN** a push ends
- **THEN** the state file names the branch, the commit and the tree that went in

### Requirement: The sandbox must start

A push SHALL start the sandbox.
One that is gone SHALL have its state cleared, and oshbx SHALL say to run `oshbx` again.
One that cannot be read SHALL be named as such.

#### Scenario: Gone

- **WHEN** the sandbox no longer exists when a push runs
- **THEN** the push stops, the state is cleared, and oshbx says to run `oshbx <dir>` to create it again

#### Scenario: Cannot be read

- **WHEN** OpenShell cannot say whether the sandbox exists
- **THEN** the push stops and names that, and does not call the sandbox gone
