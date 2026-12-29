# sandbox-lifecycle Specification

## Purpose

The sandbox oshbx keeps for a repository: how it's named, when it's created, started, replaced and stopped,
how oshbx keeps its state.
The document also says what oshbx refuses to do to one it doesn't know.

## Requirements

### Requirement: A repository oshbx can work with

A command with `[dir]` SHALL stop, naming the way out, when the directory isn't in a git repository.
It SHALL stop the same way when the repository's top level is `$HOME` or `/`, or when it is a shallow clone.
The command stops too when `core.autocrlf` is on there,
which makes every file look edited. oshbx SHALL work with a repository in either object format of git, SHA-1 or SHA-256.

#### Scenario: A shallow clone

- **WHEN** `oshbx` runs in a shallow clone
- **THEN** oshbx stops and says to run `git fetch --unshallow` first

#### Scenario: Not a repository

- **WHEN** `oshbx` runs in a directory that is in no git repository
- **THEN** oshbx stops and says that it needs a git repository to bring commits back

#### Scenario: The home directory

- **WHEN** the directory's repository has `$HOME` as its top level
- **THEN** oshbx refuses to sandbox it

#### Scenario: Line endings converted on checkin

- **WHEN** `core.autocrlf` is on in the repository
- **THEN** oshbx stops and says to set it to `false` or `input`

### Requirement: A repository with no commit

oshbx SHALL stop, naming the way out, in a repository without a commit.
A `rebuild` is alone exempt: it creates the sandbox without a commit.

#### Scenario: No commit

- **WHEN** `oshbx` runs in a repository without a commit
- **THEN** oshbx stops and says to run `git commit --allow-empty -m init` first

### Requirement: Name of a sandbox

oshbx SHALL name a repository's sandbox
`<the first 12 characters of its directory's name>-<the first 6 hex digits of the hash of its path>`.
That is 19 characters at most, without a prefix.
The directory counts in lower case.
A run of characters that aren't a letter or a digit is one `-`, a dash the directory itself has included.
The name goes without a `-` at either end.
The hash is of the top level of the repository. oshbx SHALL NOT prefix the names of its sandboxes or their files.

#### Scenario: A long directory name

- **WHEN** a repository's directory has a long name
- **THEN** oshbx names its sandbox with 19 characters, and the checkout inside the sandbox has the whole name

#### Scenario: A short directory name

- **WHEN** a repository's directory has the name `App`, and the hash of its path starts with `1a2b3c`
- **THEN** oshbx names its sandbox `app-1a2b3c`

#### Scenario: A name with other characters

- **WHEN** a repository's directory has the name `My_Project (2)`
- **THEN** the sandbox's name starts with `my-project-2-`

#### Scenario: A dash next to other characters

- **WHEN** a repository's directory has the name `a-_b`
- **THEN** the sandbox's name starts with `a-b-`

#### Scenario: A cut at a dash

- **WHEN** a repository's directory has the name `abc-def-ghi-jkl`
- **THEN** the sandbox's name starts with `abc-def-ghi-`

#### Scenario: A name without a letter or a digit

- **WHEN** the name of a repository's directory has no letter and no digit
- **THEN** the sandbox's name starts with `repo-`

### Requirement: A name two repositories share

The name of a sandbox can be the name another repository would get.
That happens when the first 12 characters of the names of their directories are the same.
It also happens when the first 6 hex digits of the hashes of their paths are too.
The state file of a name records the directory of its repository.
When oshbx computes a name whose state file records another directory,
oshbx SHALL stop before it touches a sandbox and give the two directories.

#### Scenario: Another repository has the name

- **WHEN** oshbx runs in a repository whose name is that of a state file that records another directory
- **THEN** oshbx stops, gives that directory and this one, and doesn't push

#### Scenario: The state file records this repository

- **WHEN** oshbx runs in a repository whose state file records its directory
- **THEN** oshbx goes on as usual

### Requirement: The checkout in the sandbox

A repository SHALL live at `/sandbox/<basename of its top level>` in the sandbox.

#### Scenario: The path of the tree

- **WHEN** oshbx pushes a repository whose directory has the name `app`
- **THEN** its tree is at `/sandbox/app` in the sandbox

### Requirement: The checkout stays where it's

The checkout of the project, and every extra checkout, SHALL be a plain directory of the sandbox,
at the same path in every sandbox.
That way `openshell sandbox download` and the editor keep working.
The sandbox user can move it or remove it, and oshbx SHALL NOT.
When its path is a link, or something else than a directory, oshbx SHALL treat the checkout as gone.
A checkout that is gone SHALL come back at the next push.

#### Scenario: A move

- **WHEN** the agent moves, renames or removes the checkout, or an extra checkout, in the sandbox
- **THEN** the next pull says `<sandbox>:<path> is gone: its unsynced changes are lost`,
  and the next push puts the tree at its path again

#### Scenario: A link at its path

- **WHEN** the path of the checkout is a link, or `.git` in it is one
- **THEN** the next pull reports the checkout as gone, and the next push clears the link and puts the tree there

#### Scenario: A synced directory that appears

- **WHEN** a hook declares a synced directory that the sandbox doesn't hold
- **THEN** the next session that pushes sends that checkout in, and oshbx doesn't replace the sandbox

#### Scenario: A session that joins

- **WHEN** a session joins a sandbox that doesn't have a synced directory declared since
- **THEN** it goes on, since a session that joins never replaces the sandbox

#### Scenario: A synced directory that is no longer declared

- **WHEN** an extra checkout is no longer declared, or its hook fails once
- **THEN** its directory stays in the sandbox, and oshbx doesn't sync it any more

#### Scenario: A pull or a stop

- **WHEN** `oshbx pull` or `oshbx stop` runs for a sandbox that doesn't have a synced directory declared since
- **THEN** the sandbox isn't replaced

### Requirement: The state file

`${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/<sandbox>.env` SHALL record the host directory, the sandbox directory,
the branch, the host's commit and the tree of the last sync.
That tree is the base of the next pull. oshbx SHALL refuse a sandbox it has no state file for.

#### Scenario: Written at creation

- **WHEN** oshbx creates a sandbox
- **THEN** its state file exists from the start, empty until the first push

### Requirement: Creation

oshbx SHALL create a sandbox from the final image, the assembled policy,
the volumes a plugin mounts and one provider per profile,
annotated with `oshbx-repo=<top level of the repository>`
and with `oshbx-sync=<the directories oshbx syncs into, separated by commas>`.
It SHALL return once the sandbox exists, holds the saved state of the plugins, and has the layout marker.

#### Scenario: A profile without a provider

- **WHEN** a profile is on and OpenShell has no provider for it
- **THEN** oshbx stops before creating the sandbox and says to run `oshbx setup`

#### Scenario: The annotation

- **WHEN** oshbx creates a sandbox
- **THEN** `oshbx ls` names its repository from the annotation

#### Scenario: No plugin that mounts

- **WHEN** oshbx creates a sandbox and no plugin mounts a volume
- **THEN** the call goes without a configuration of the driver,
  and the checkout of the project is a plain directory of the sandbox

#### Scenario: The saved state is back

- **WHEN** oshbx creates a sandbox and has saved state for it
- **THEN** the sandbox holds it when the command returns

### Requirement: A failed creation leaves nothing to stop

When the creation of a sandbox fails, oshbx SHALL NOT try to stop it, since a failed one leaves nothing to stop.
A signal meant for oshbx alone that ends it during the creation SHALL take the sandbox away again.
That way the sandbox doesn't remain without an owner.
An interrupt from the keyboard counts, as the step runs in the background and ignores it.

#### Scenario: Creation fails

- **WHEN** OpenShell fails to create the sandbox
- **THEN** oshbx stops with the error and doesn't try to stop the sandbox

#### Scenario: A signal during the creation

- **WHEN** a signal meant for oshbx alone ends it while it creates a sandbox
- **THEN** oshbx deletes the sandbox

### Requirement: Start

Before a command uses a sandbox, oshbx SHALL start it unless it's Ready. oshbx SHALL stop a sandbox in Error first.
For one that doesn't start, oshbx SHALL print what OpenShell said. oshbx SHALL tell a sandbox
that doesn't exist apart from one that it can't read.

#### Scenario: In Error

- **WHEN** the sandbox is in phase Error
- **THEN** oshbx stops it before it starts it

#### Scenario: It doesn't start

- **WHEN** OpenShell can't start the sandbox
- **THEN** oshbx prints `sandbox <name> does not start` with what OpenShell said

### Requirement: The layout marker

At creation oshbx SHALL write a marker in the sandbox.
It holds oshbx's layout, the image, and a hash of the volumes the plugins mount, the policy,
and the profiles. oshbx SHALL replace a sandbox whose marker differs from the one it computes at the next start.

#### Scenario: A stale marker

- **WHEN** the marker in the sandbox differs from the computed one
- **THEN** oshbx pulls the sandbox and replaces it

#### Scenario: A matching marker

- **WHEN** the marker matches
- **THEN** oshbx keeps the sandbox

#### Scenario: An unreadable marker

- **WHEN** the sandbox doesn't answer the read of its marker
- **THEN** oshbx stops and says it can't read the layout marker.
  It doesn't pull or replace anything then

### Requirement: Not replaced with unsynced work

oshbx SHALL NOT replace a sandbox that has work which wasn't pulled back, or that is unreadable,
nor one with an extra checkout in that state.
A stash, and a branch whose commits aren't in `HEAD`, SHALL count as work that wasn't pulled back.
It SHALL name `oshbx pull` and `oshbx discard` as the two ways out.
When it kept the sandbox for a stash or such a branch,
the message SHALL name them and say that `oshbx pull` doesn't bring them.

#### Scenario: Unsynced work

- **WHEN** oshbx must replace the sandbox and it has work that wasn't pulled
- **THEN** oshbx doesn't delete anything and names the two ways out

#### Scenario: Nothing to lose

- **WHEN** the sandbox doesn't start and has no unsynced work
- **THEN** it's replaced

#### Scenario: An unreadable extra checkout

- **WHEN** oshbx must replace a sandbox whose project checkout has no push
  and whose extra checkout has an unreadable tree
- **THEN** oshbx doesn't delete anything, and the message gives that checkout and the two ways out

#### Scenario: A stash

- **WHEN** the agent stashed an edit and oshbx must replace the sandbox
- **THEN** oshbx doesn't delete anything, and the message gives the stash and says that `oshbx pull` doesn't bring it

#### Scenario: A branch not merged

- **WHEN** the agent committed on a branch it switched away from and oshbx must replace the sandbox
- **THEN** oshbx doesn't delete anything, and the message gives the branch and says that `oshbx pull` doesn't bring it

### Requirement: A pull before a replacement

When oshbx must replace a sandbox, it SHALL pull it first.
A failed pull SHALL mean that oshbx doesn't replace it, since that would delete its work.

#### Scenario: The pull fails

- **WHEN** the pull before a replacement fails
- **THEN** the sandbox isn't replaced

### Requirement: An unknown sandbox remains untouched

A sandbox that exists without a state file MAY hold work oshbx can't merge. oshbx SHALL NOT push into it, pull from it,
or delete it.

#### Scenario: A push

- **WHEN** `oshbx push` runs for a sandbox without a state file
- **THEN** oshbx doesn't push, and the sandbox's checkout stays as it's

#### Scenario: A pull

- **WHEN** `oshbx pull` runs for a sandbox without a state file that exists
- **THEN** oshbx refuses it and names `oshbx discard`

#### Scenario: A push while it's unreadable

- **WHEN** `oshbx push` runs without a state file and OpenShell can't say whether the sandbox exists
- **THEN** oshbx names that, and doesn't call the sandbox unknown

#### Scenario: No sandbox at all

- **WHEN** `oshbx pull` runs without a state file and no sandbox exists
- **THEN** oshbx says there is nothing to pull

### Requirement: Stopping an unknown sandbox loses nothing

`oshbx stop` SHALL stop a sandbox without a state file without a pull, and say that the stop came without a pull.

#### Scenario: Stop without a state file

- **WHEN** `oshbx stop` runs for a sandbox without a state file
- **THEN** oshbx stops the sandbox and doesn't pull

### Requirement: Stop at the end

A command that used a sandbox SHALL stop it when it ends, also when it failed.
When oshbx can't stop the sandbox, it SHALL say so and give the command.

#### Scenario: A failed pull

- **WHEN** a pull fails
- **THEN** oshbx stops the sandbox at its end

#### Scenario: A stop that fails

- **WHEN** OpenShell can't stop the sandbox
- **THEN** oshbx prints a warning with `openshell sandbox stop <name>`

#### Scenario: No such sandbox

- **WHEN** a command ends and the sandbox no longer exists
- **THEN** oshbx doesn't try to stop it

### Requirement: Stop with open conflicts

`oshbx stop` SHALL stop the sandbox while conflicts of the last pull remain unresolved. oshbx doesn't pull then,
as the work of that pull is already in the working tree, and oshbx SHALL say so.

#### Scenario: Open conflicts

- **WHEN** `oshbx stop` runs and conflicts of the last pull remain unresolved
- **THEN** oshbx doesn't pull and stops the sandbox, after it gives the count of conflicts that remain open

### Requirement: Discard keeps a copy first

`oshbx discard` SHALL keep what the sandbox still contains under `refs/oshbx-sync/<sandbox>.discarded-<timestamp>` in
each of its repositories.
It SHALL then forget the sandbox with everything oshbx recorded for it, the saved state of the plugins alone excepted.
With `--state` it SHALL remove every saved directory of the sandbox too, and say so.
The next `oshbx` starts it from the working tree.

#### Scenario: What's kept

- **WHEN** `oshbx discard` runs for a sandbox whose tree differs from the last sync
- **THEN** a ref contains that tree, and the state files, the conflict records and the extra checkouts no longer exist

#### Scenario: The saved state

- **WHEN** `oshbx discard` runs for a sandbox with saved state
- **THEN** the saved state stays

#### Scenario: Discard with the state flag

- **WHEN** `oshbx discard --state` runs for a sandbox with saved state
- **THEN** the sandbox is forgotten as `oshbx discard` forgets it, its saved state is gone, and oshbx says so

#### Scenario: No push

- **WHEN** `oshbx discard` runs for a sandbox without a push
- **THEN** oshbx doesn't keep anything, and says that the next session starts the sandbox from the working tree

#### Scenario: An orphan branch

- **WHEN** `oshbx discard` runs for a sandbox whose checkout is on a branch without a commit
- **THEN** oshbx keeps the tree of that checkout under the ref

### Requirement: Discard keeps the commits

The ref that `oshbx discard` keeps SHALL hold a commit whose parent is the last commit of the checkout.
That way `git log` and `git show` reach the commits of the sandbox with their messages.
When the checkout has no commit, the ref SHALL hold the tree alone.

#### Scenario: The commits of the sandbox

- **WHEN** `oshbx discard` runs for a sandbox that committed on its branch and whose tree differs from the last sync
- **THEN** the parent of the commit under the ref is the last commit of the sandbox,
  and `git log` lists it with its message

### Requirement: Discard of a sandbox that no longer exists

When the sandbox no longer exists, `oshbx discard` SHALL say there was nothing left to keep and remove its state file.
The state oshbx saved for the plugins SHALL stay, and oshbx SHALL name it.
With `--state` it SHALL remove every saved directory of the sandbox too, and say so.

#### Scenario: Gone

- **WHEN** `oshbx discard` runs and OpenShell has no such sandbox
- **THEN** oshbx says so.
  It removes the state file, and gives the saved state of the sandbox

#### Scenario: Gone, with the state flag

- **WHEN** `oshbx discard --state` runs and OpenShell has no such sandbox
- **THEN** oshbx removes the state file and every saved directory of the sandbox, and says so

### Requirement: Discard saves the whole tree of an unknown sandbox

For a sandbox without a state file, `oshbx discard` SHALL save the tree of the project checkout against the empty tree,
under the ref.
It SHALL then forget the sandbox.

#### Scenario: Then oshbx makes it anew

- **WHEN** `oshbx discard` runs for a sandbox without a state file, and then `oshbx` runs
- **THEN** the tree is under a ref, and oshbx creates the sandbox from the working tree

#### Scenario: In the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format and `oshbx discard` runs
  for a sandbox without a state file
- **THEN** oshbx saves the tree under a ref, compared with the empty tree of that form

### Requirement: Discard of checkouts with unreadable trees

oshbx SHALL name a checkout whose tree is unreadable, and keep none of its tree. oshbx keeps the others.
A base tree in the state file that is no tree id, or that the sandbox no longer contains, SHALL not change the result.
The whole tree comes back all the same.

#### Scenario: A base tree that is no tree id

- **WHEN** the state file's base tree isn't a tree id and `oshbx discard` runs
- **THEN** oshbx keeps the tree of the sandbox under a ref

#### Scenario: The sandbox no longer has the tree of the last sync

- **WHEN** the sandbox no longer holds the tree of the last sync
- **THEN** `oshbx discard` saves its whole tree under a ref

#### Scenario: An extra checkout whose host checkout no longer exists

- **WHEN** `oshbx discard` runs for a sandbox with an extra checkout whose host directory no longer exists
- **THEN** oshbx names that checkout as not kept, and deals with the sandbox's own state file as usual

### Requirement: A discard that can't start the sandbox

When the sandbox doesn't start, `oshbx discard` SHALL warn that it drops the work of the sandbox,
and forget the sandbox.

#### Scenario: It doesn't start

- **WHEN** the sandbox doesn't start and `oshbx discard` runs
- **THEN** oshbx warns that it drops the work, and forgets the sandbox

### Requirement: Halt

`oshbx halt` SHALL stop every oshbx sandbox that is not Stopped, that no session uses, and whose sync lock is free.
At boot it SHALL wait up to 30 seconds for the gateway to answer.

#### Scenario: Unused sandboxes

- **WHEN** `oshbx halt` runs and three oshbx sandboxes are up, none with a session
- **THEN** `oshbx halt` stops all three

#### Scenario: One with a session

- **WHEN** one of them has a session
- **THEN** `oshbx halt` leaves that one running and stops the others

#### Scenario: A sandbox under sync

- **WHEN** one of them has its sync lock held by a running command
- **THEN** `oshbx halt` leaves that one alone

#### Scenario: The gateway doesn't answer

- **WHEN** the gateway hasn't answered after 30 seconds
- **THEN** oshbx stops and says that the OpenShell gateway doesn't answer

### Requirement: Listing sandboxes

`oshbx ls` SHALL print one line per oshbx sandbox.
The fields, separated by tabs, are the name of the sandbox, then the top level of its checkout.
The last field holds the harnesses with a session on it, or nothing.
It SHALL read every page of the list, as `oshbx halt` and `oshbx setup` do.

#### Scenario: Sandbox and checkout

- **WHEN** two repositories have a sandbox
- **THEN** `oshbx ls` prints one line for each, with the top level of its checkout as the second field

#### Scenario: A second page

- **WHEN** OpenShell lists its sandboxes on two pages
- **THEN** `oshbx ls` prints the sandboxes of both pages

#### Scenario: A gateway that doesn't answer

- **WHEN** `oshbx ls` runs and the OpenShell gateway doesn't answer
- **THEN** oshbx stops and says so, without printing a list

#### Scenario: A session

- **WHEN** a session of the `claude` harness runs on one of them
- **THEN** the third field of its line is `claude`, and is empty for the other

### Requirement: Prune

`oshbx prune` SHALL delete, with its state,
every sandbox of oshbx in phase Stopped whose sync lock is free and that no session uses.
Its project checkout and extra checkouts SHALL be as the last push or pull left them.
Before it deletes a sandbox, it SHALL save what the plugins persist in it.
It SHALL read every page of the list first, and SHALL do nothing when the gateway doesn't answer.
For every sandbox it keeps, oshbx SHALL give the command that deals with it.

#### Scenario: Nothing to lose

- **WHEN** a stopped sandbox has no checkout that differs from its last sync
- **THEN** oshbx deletes it and its sync state, and says that it pruned the sandbox

#### Scenario: The saved state

- **WHEN** `oshbx prune` deletes a sandbox in which a session ran and a plugin persists a directory
- **THEN** oshbx starts the sandbox and saves the directory under `<sandbox>.state`.
  Then it deletes the sandbox

#### Scenario: A save that fails

- **WHEN** the save before the delete fails
- **THEN** oshbx keeps the sandbox, and the message gives `oshbx pull <dir>`

#### Scenario: No push

- **WHEN** oshbx never pushed into a stopped sandbox
- **THEN** it deletes it without starting it

#### Scenario: Unsynced work

- **WHEN** the checkout of a stopped sandbox, or that of one of its extra checkouts,
  differs from its last sync or is unreadable.
  Or it holds a stash or a branch whose commits aren't in `HEAD`
- **THEN** oshbx keeps the sandbox, and the message gives `oshbx pull` and `openshell sandbox delete`.
  For a stash or such a branch it names them and says that `oshbx pull` doesn't bring them

#### Scenario: A session

- **WHEN** a session uses the sandbox
- **THEN** oshbx keeps it, and the message gives the harnesses

#### Scenario: Under sync

- **WHEN** a running oshbx command holds the sync lock of the sandbox
- **THEN** oshbx keeps it, and the message says another oshbx command syncs it

#### Scenario: Not stopped

- **WHEN** the sandbox is in another phase
- **THEN** oshbx keeps it, and the message gives the phase

#### Scenario: An unknown sandbox

- **WHEN** the sandbox has no state file
- **THEN** oshbx keeps it, and the message gives `oshbx discard` and `openshell sandbox delete`

#### Scenario: It doesn't start

- **WHEN** the sandbox doesn't start
- **THEN** oshbx keeps it, and the message gives `openshell sandbox delete`

#### Scenario: A second page

- **WHEN** OpenShell lists its sandboxes on two pages
- **THEN** oshbx prunes the sandboxes of both pages

#### Scenario: The gateway doesn't answer

- **WHEN** `oshbx prune` runs and the OpenShell gateway doesn't answer
- **THEN** oshbx stops and says so, and leaves the sandboxes alone

#### Scenario: A delete that fails

- **WHEN** OpenShell can't delete a sandbox
- **THEN** oshbx keeps the state of the sandbox and exits with status 1.
  The warning gives `openshell sandbox delete <name>`.

### Requirement: Prune forgets a sandbox that no longer exists

`oshbx prune` SHALL remove the state of a sandbox of oshbx that OpenShell no longer lists, and SHALL say so.
Its saved state SHALL stay, unless `--state` is given.

#### Scenario: A sandbox that no longer exists

- **WHEN** a sandbox of oshbx is no longer listed
- **THEN** oshbx removes its state, and says that it forgot the sandbox

#### Scenario: It's still there

- **WHEN** a sandbox of oshbx is missing from the list but still exists, or a command syncs it
- **THEN** its state stays

### Requirement: The saved state that prune removes

`oshbx prune` SHALL keep the saved state of every sandbox it deletes or forgets, and SHALL name it.
`oshbx prune --state` SHALL remove the saved state of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
The saved state of the sandboxes that stay SHALL stay.

#### Scenario: Without the state flag

- **WHEN** `oshbx prune` deletes a sandbox that has saved state
- **THEN** the state stays, and oshbx names it

#### Scenario: With the state flag

- **WHEN** `oshbx prune --state` deletes a sandbox
- **THEN** oshbx removes its saved state with it, and says so

#### Scenario: A sandbox that no longer exists

- **WHEN** `oshbx prune --state` runs and a sandbox of oshbx is no longer listed
- **THEN** oshbx removes its saved state, and says that it forgot the sandbox

#### Scenario: A sandbox that stays

- **WHEN** `oshbx prune --state` keeps a sandbox
- **THEN** its saved state stays

### Requirement: One sandbox for every harness that is on

A repository SHALL have one sandbox, whatever the number of harnesses that are on.
The image of the sandbox contains every harness that is on, and `push`, `pull`, `stop`,
`rebuild` and `discard` act on that sandbox alone.

#### Scenario: Harnesses that share the sandbox

- **WHEN** two harnesses are on and `oshbx push` runs for a repository
- **THEN** one sandbox receives the push, and its image contains both harnesses

### Requirement: Discard saves first

`oshbx discard` SHALL save each directory the plugins persist or cache before it forgets the sandbox.
When such a save fails there, oshbx SHALL print one line and go on.
The line says the last copy remains and doesn't give a command: the user gives the sandbox up.
`oshbx discard --state` SHALL run without a save.

#### Scenario: A save that fails

- **WHEN** a save fails while `oshbx discard` runs
- **THEN** oshbx prints one line that says the last copy remains, without a command, and forgets the sandbox

### Requirement: The runtime directory of a sandbox

OpenShell keeps a directory per sandbox under `$XDG_RUNTIME_DIR/os-s/s/<id>` and mounts it into the sandbox.
A reboot removes it, and OpenShell doesn't make it again at a start.
Before oshbx asks OpenShell to start a sandbox,
it SHALL make that directory when `$XDG_RUNTIME_DIR/os-s` exists and the directory of the sandbox is missing.
When `$XDG_RUNTIME_DIR/os-s` doesn't exist, oshbx SHALL make nothing.
A directory that exists stays as it is.

#### Scenario: The directory is gone

- **WHEN** the sandbox exists, `$XDG_RUNTIME_DIR/os-s` exists and the directory of the sandbox under it doesn't
- **THEN** oshbx makes the directory before it asks OpenShell to start the sandbox, and the sandbox starts

#### Scenario: OpenShell keeps no runtime state there

- **WHEN** `$XDG_RUNTIME_DIR/os-s` doesn't exist
- **THEN** oshbx makes nothing

#### Scenario: The directory exists

- **WHEN** the directory of the sandbox exists and holds files of OpenShell
- **THEN** oshbx changes nothing in it

### Requirement: The ways out when the sandbox doesn't start

`oshbx pull` needs the sandbox to run.
When oshbx must replace a sandbox because it doesn't start, oshbx SHALL NOT give `oshbx pull` as a way out.
It SHALL say that the sandbox doesn't start and that its work can't be read,
and give `oshbx diagnose` and `oshbx discard`.

#### Scenario: It doesn't start

- **WHEN** oshbx must replace the sandbox because it doesn't start,
  and the sandbox has work that wasn't pulled or that oshbx can't read
- **THEN** oshbx doesn't delete anything, says that the sandbox doesn't start and that its work can't be read,
  and gives `oshbx diagnose` and `oshbx discard`
