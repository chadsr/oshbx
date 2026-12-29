# push Specification (Delta)

## Purpose

A push puts the host's branch and working tree, uncommitted edits included,
into the sandbox's checkout before an agent runs. oshbx records what it pushed so that the work can come back.

## ADDED Requirements

### Requirement: What goes in

A push SHALL send the host's branch and working tree, uncommitted edits included.
A file the host deleted since the last commit SHALL disappear from the sandbox too.

#### Scenario: A deleted file

- **WHEN** the host deleted a committed file
- **THEN** the sandbox's checkout no longer holds it after the push

#### Scenario: A staged rename

- **WHEN** the host staged a rename
- **THEN** the old path no longer exists in the sandbox and the new path is there

#### Scenario: An ignored file stays home

- **WHEN** the host's working tree holds a file that git ignores
- **THEN** the file isn't in the sandbox after the push

#### Scenario: A link to a directory

- **WHEN** the host's tree contains a link to a directory
- **THEN** it goes in as a link, and nothing of the directory it points to goes in

#### Scenario: A file behind a filter

- **WHEN** the host's tree contains a file that goes through a clean filter
- **THEN** it goes in as it's on disk, and the push doesn't warn about it

#### Scenario: A detached HEAD

- **WHEN** the host has a detached HEAD
- **THEN** the checkout in the sandbox has a detached HEAD at the same commit,
  and a commit of the agent moves the HEAD of the host

### Requirement: Commits go in as a bundle

When the sandbox doesn't hold the host's commit,
the commits SHALL go in as a git bundle with what the sandbox lacks. oshbx SHALL make the checkout from it.
Otherwise oshbx makes the checkout from the commit the sandbox already has.

#### Scenario: A new commit on the host

- **WHEN** the host made a commit since the last push
- **THEN** the push uploads a bundle with it in, and the sandbox's checkout is at that commit

### Requirement: A new checkout

The sandbox's checkout SHALL copy the host's branch:
oshbx checks it out by force and removes untracked files. git SHALL ignore `.oshbx-sync-out/` in that checkout.
A new checkout SHALL be in the object format of the repository on the host, SHA-1 or SHA-256.

#### Scenario: Untracked files in the sandbox

- **WHEN** the agent left an untracked file in the checkout and a push runs
- **THEN** the file no longer exists after the push

#### Scenario: A repository in the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format
- **THEN** the checkout oshbx makes is in that form, and commits go in and come back

#### Scenario: A checkout in another object format

- **WHEN** the sandbox contains a checkout in another object format than the repository on the host
- **THEN** a push makes it anew, in the object format of the repository

### Requirement: Submodules go in as plain files

A submodule, and a repository cloned inside the checkout, SHALL go in as a plain directory.
The push reads them as a git of their own does.
That covers what they track and what they ignore by their own rules.
No `.git` SHALL go in, at any depth. oshbx SHALL remove the previous copy of a submodule first.

#### Scenario: A submodule

- **WHEN** the host's tree contains a submodule
- **THEN** the sandbox's checkout holds it as plain files, and no `.git` is inside

#### Scenario: A repository cloned inside the checkout

- **WHEN** the host's working tree holds a repository cloned inside the checkout that isn't tracked
- **THEN** its files go in, without its `.git`, and the push doesn't fail on a file git can't upload

### Requirement: A push pulls first

A push into a sandbox that has a state file SHALL pull first.
It SHALL stop when that pull fails, or ends in conflicts that aren't resolved.

#### Scenario: Unresolved conflicts

- **WHEN** the last pull left conflicts that aren't resolved
- **THEN** the push stops and says to resolve them first

### Requirement: Emptying the state before the upload

The upload makes the sandbox's checkout anew.
Before it, oshbx SHALL empty the state file.
That way a push that fails after its pull doesn't offer a tree as the base of the next pull.

#### Scenario: A push that fails after its pull

- **WHEN** the pull before a push succeeds and a later step of the push fails
- **THEN** the state file is empty, and the push can run again

### Requirement: An empty checkout isn't uploaded

oshbx SHALL NOT upload an empty checkout.
What the agent adds there comes back with the pull.

#### Scenario: No files

- **WHEN** the host's tree is empty
- **THEN** oshbx doesn't upload, and an edit the agent makes still comes back

### Requirement: Recording the pushed tree

After the upload and the hooks, oshbx SHALL record as the base of the next pull the tree the sandbox reports.
It SHALL accept a tree id and nothing else.
Anything else SHALL stop oshbx, which gives the reason and keeps the text out of the state.

#### Scenario: Not a tree id

- **WHEN** the sandbox prints something other than a tree id
- **THEN** oshbx stops and gives the reason.
  The state file doesn't contain a tree

### Requirement: Naming the files the upload left out

oshbx SHALL name, as a warning that never stops the push, the files the upload left out or changed.
The warning lists at most 20 of them, and the number of the rest.

#### Scenario: Files left out

- **WHEN** the upload left a file out of the sandbox
- **THEN** the push warns and names the file

#### Scenario: All carried

- **WHEN** the sandbox contains every file as it's on the host
- **THEN** the push says nothing of it

#### Scenario: A tree new to the host

- **WHEN** the sandbox's tree isn't one the host has and oshbx left files out
- **THEN** they're named all the same

### Requirement: The git identity goes along

oshbx SHALL copy the host's `user.name` and `user.email` into the sandbox's checkout, each that has a value.
That way the agent's commits have the user as author.

#### Scenario: Both set

- **WHEN** the git configuration of the host specifies a user
- **THEN** the sandbox's checkout names the same user after the push

### Requirement: The state after a push

A push SHALL record in the state file the branch, the host's commit and the pushed tree.

#### Scenario: After the upload

- **WHEN** a push ends
- **THEN** the state file gives the branch, the commit, and the tree that went in

### Requirement: The sandbox must start

A push SHALL start the sandbox.
For one that no longer exists oshbx SHALL clear the state and say to run `oshbx` again.
For one oshbx can't read, the message SHALL say so.

#### Scenario: Gone

- **WHEN** the sandbox no longer exists when a push runs
- **THEN** the push stops and clears the state, and oshbx says to run `oshbx <dir>` to create it again

#### Scenario: Unreadable

- **WHEN** OpenShell can't say whether the sandbox exists
- **THEN** the push stops and names that, and doesn't call the sandbox gone
