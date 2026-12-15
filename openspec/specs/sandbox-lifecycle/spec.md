# sandbox-lifecycle Specification

## Purpose

The sandbox oshbx keeps for a repository: how it is named, when it is created, started, replaced and stopped,
how its state is kept, and what oshbx refuses to do to one it does not know.

## Requirements

### Requirement: A repository oshbx can work with

A command with `[dir]` SHALL stop, naming the way out, when the directory is not in a git repository,
when the top level of its repository is `$HOME` or `/`, when the repository is a shallow clone,
or when `core.autocrlf` is on there, which makes every file look edited.
A repository SHALL be worked with in either object format of git, SHA-1 or SHA-256.

#### Scenario: A shallow clone

- **WHEN** `oshbx` runs in a shallow clone
- **THEN** oshbx stops and says to run `git fetch --unshallow` first

#### Scenario: Not a repository

- **WHEN** `oshbx` runs in a directory that is in no git repository
- **THEN** oshbx stops and says that oshbx needs git to carry commits back

#### Scenario: The home directory

- **WHEN** the directory's repository has `$HOME` as its top level
- **THEN** oshbx refuses to sandbox it

#### Scenario: Line endings converted on checkin

- **WHEN** `core.autocrlf` is on in the repository
- **THEN** oshbx stops and says to set it to `false` or `input`

### Requirement: A repository with no commit

oshbx SHALL stop, naming the way out, in a repository without a commit.
A `rebuild` is alone exempt: it creates the sandbox and needs no commit.

#### Scenario: No commit

- **WHEN** `oshbx` runs in a repository without a commit
- **THEN** oshbx stops and says to run `git commit --allow-empty -m init` first

### Requirement: Name of a sandbox

A repository's sandbox SHALL be named `osb-<5 of the basename>-<8 of the hash of its path>`: 18 characters,
under the gateway's limit of 19.
A sandbox is found by its name, so the prefix does not follow a rename of the command: its volumes stay with it.

#### Scenario: A long directory name

- **WHEN** a repository's directory has a long name
- **THEN** its sandbox is named with 18 characters, and the checkout inside the sandbox keeps the whole name

### Requirement: One sandbox per repository

A repository SHALL have one sandbox, whatever the number of agents that are on.
Every agent that is on is installed in it, and `push`, `pull`, `stop`,
`rebuild` and `discard` act on that sandbox alone.

#### Scenario: Two agents on

- **WHEN** two agents are on and `oshbx push` runs for a repository
- **THEN** one sandbox receives the push, and its image holds both agents

### Requirement: The checkout in the sandbox

A repository SHALL live at `/sandbox/<basename of its top level>` in the sandbox.

#### Scenario: Where the tree lands

- **WHEN** a repository whose directory is named `app` is pushed
- **THEN** its tree is at `/sandbox/app` in the sandbox

### Requirement: The checkout stays where it is

The checkout of the project, and every extra checkout, SHALL be the mount point of a volume of its own in the sandbox.
The sandbox user can read and write inside it but cannot move, rename or remove it,
so no work is lost by a directory that is no longer where oshbx looks for it.
The paths stay as they are, so `openshell sandbox download` and the editor keep working.

#### Scenario: A move is refused

- **WHEN** the agent moves, renames or removes the checkout, or an extra checkout, in the sandbox
- **THEN** the system refuses it, and the files inside stay where they are

#### Scenario: A synced directory that appears

- **WHEN** a synced directory is declared that the sandbox has no mount for,
  since the mounts are fixed when a sandbox is created
- **THEN** the next session that pushes, and a push, pull the sandbox and replace it, and the new sandbox has the mount

#### Scenario: A session that joins

- **WHEN** a session joins a sandbox that has no mount for a synced directory
- **THEN** it stops, since a session that joins never replaces the sandbox

#### Scenario: A synced directory that is no longer declared

- **WHEN** an extra checkout is no longer declared, or its hook fails once
- **THEN** nothing is replaced, and the mount stays until the next replacement

#### Scenario: A pull or a stop

- **WHEN** `oshbx pull` or `oshbx stop` runs for a sandbox that has no mount for a synced directory
- **THEN** the sandbox is not replaced

### Requirement: The state file

`${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/<sandbox>.env` SHALL record the host directory, the sandbox directory,
the branch, the host's commit and the tree of the last sync,
which is the base of the next pull. oshbx SHALL refuse a sandbox it has no state file for.

#### Scenario: Written at creation

- **WHEN** oshbx creates a sandbox
- **THEN** its state file exists from the start, empty until the first push

### Requirement: Creation

oshbx SHALL create a sandbox from the final image, the assembled policy,
the declared volumes and one provider per profile,
annotated with `oshbx-repo=<top level of the repository>`
and with `oshbx-sync=<the directories oshbx syncs into, separated by commas>`.
It SHALL return once the sandbox exists, and write the layout marker.

#### Scenario: A profile without a provider

- **WHEN** a profile is on and OpenShell has no provider for it
- **THEN** oshbx stops before creating the sandbox and says to run `oshbx setup`

#### Scenario: The annotation

- **WHEN** a sandbox is created
- **THEN** `oshbx ls` names its repository from the annotation

### Requirement: A failed creation leaves nothing to stop

When the creation of a sandbox fails, oshbx SHALL NOT try to stop it, since a failed one leaves nothing to stop.
A signal meant for oshbx alone that ends it during the creation SHALL take the sandbox away again,
so that none is left that is nobody's.
An interrupt from the keyboard counts, as the step runs in the background and ignores it.

#### Scenario: Creation fails

- **WHEN** OpenShell fails to create the sandbox
- **THEN** oshbx stops with the error and makes no call to stop the sandbox

#### Scenario: A signal during the creation

- **WHEN** a signal meant for oshbx alone ends it while it creates a sandbox
- **THEN** the sandbox is deleted, and none of it is left

### Requirement: Start

Before a command uses a sandbox, oshbx SHALL start it unless it is Ready.
A sandbox in Error SHALL be stopped first.
One that does not start SHALL be named with what OpenShell said.
No such sandbox SHALL be told apart from one that cannot be read.

#### Scenario: In Error

- **WHEN** the sandbox is in phase Error
- **THEN** oshbx stops it before it starts it

#### Scenario: It does not start

- **WHEN** OpenShell cannot start the sandbox
- **THEN** oshbx prints `sandbox <name> does not start` with what OpenShell said

### Requirement: The layout marker

At creation oshbx SHALL write a marker in the sandbox: oshbx's layout, the image,
and a hash of the volumes the agents and plugins declare, the policy and the profiles.
The volumes of the synced directories SHALL be left out of that hash,
since one that is no longer needed is no reason to replace a sandbox.
A sandbox whose marker differs from the one oshbx computes SHALL be replaced at its next start.

#### Scenario: A stale marker

- **WHEN** the marker in the sandbox differs from the computed one
- **THEN** the sandbox is pulled and replaced

#### Scenario: A matching marker

- **WHEN** the marker matches
- **THEN** the sandbox is kept

#### Scenario: A marker that cannot be read

- **WHEN** the sandbox does not answer the read of its marker
- **THEN** oshbx stops and says it cannot read the layout marker; nothing is pulled and nothing is replaced

### Requirement: Not replaced with unsynced work

oshbx SHALL NOT replace a sandbox that holds work which was not pulled back, or that cannot be read,
nor one with an extra checkout in that state.
It SHALL name `oshbx pull` and `oshbx discard` as the two ways out.

#### Scenario: Unsynced work

- **WHEN** the sandbox must be replaced and holds work that was not pulled
- **THEN** nothing is deleted and oshbx names the two ways out

#### Scenario: Nothing to lose

- **WHEN** the sandbox does not start and holds no unsynced work
- **THEN** it is replaced

#### Scenario: An extra checkout that cannot be read

- **WHEN** the sandbox must be replaced, nothing was pushed into its project checkout,
  and the checkout of an extra checkout in it cannot be read
- **THEN** nothing is deleted, and the message names that checkout and the two ways out

### Requirement: A pull before a replacement

When a sandbox must be replaced, oshbx SHALL pull it first.
A failed pull SHALL mean it is not replaced, since its work would be deleted with it.

#### Scenario: The pull fails

- **WHEN** the pull before a replacement fails
- **THEN** the sandbox is not replaced

### Requirement: An unknown sandbox is left alone

A sandbox that exists without a state file MAY hold work oshbx cannot merge.
Nothing SHALL be pushed into it, pulled from it, or deleted.

#### Scenario: A push

- **WHEN** `oshbx push` runs for a sandbox without a state file
- **THEN** nothing is pushed and the sandbox's checkout stays as it is

#### Scenario: A pull

- **WHEN** `oshbx pull` runs for a sandbox without a state file that exists
- **THEN** oshbx refuses it and names `oshbx discard`

#### Scenario: A push while it cannot be read

- **WHEN** `oshbx push` runs without a state file and OpenShell cannot say whether the sandbox exists
- **THEN** oshbx names that, and does not call the sandbox unknown

#### Scenario: No sandbox at all

- **WHEN** `oshbx pull` runs without a state file and no sandbox exists
- **THEN** oshbx says there is nothing to pull

### Requirement: Stopping an unknown sandbox loses nothing

`oshbx stop` SHALL stop a sandbox without a state file without a pull, and say that nothing was pulled.

#### Scenario: Stop without a state file

- **WHEN** `oshbx stop` runs for a sandbox without a state file
- **THEN** the sandbox is stopped and no pull is made

### Requirement: Stop at the end

A command that used a sandbox SHALL stop it when it ends, also when it failed.
When the sandbox cannot be stopped, oshbx SHALL say so and name the command.

#### Scenario: A failed pull

- **WHEN** a pull fails
- **THEN** the sandbox is stopped at its end

#### Scenario: It cannot be stopped

- **WHEN** OpenShell cannot stop the sandbox
- **THEN** oshbx prints a warning with `openshell sandbox stop <name>`

#### Scenario: No such sandbox

- **WHEN** a command ends and the sandbox no longer exists
- **THEN** oshbx makes no call to stop it

### Requirement: Stop with open conflicts

`oshbx stop` SHALL stop the sandbox while conflicts of the last pull are unresolved.
Nothing is pulled then, as the work of that pull is in the working tree, and oshbx SHALL say so.

#### Scenario: Open conflicts

- **WHEN** `oshbx stop` runs and conflicts of the last pull are unresolved
- **THEN** oshbx pulls nothing, says how many conflicts are unresolved, and stops the sandbox

### Requirement: Discard keeps a copy first

`oshbx discard` SHALL keep what the sandbox still holds under `refs/oshbx-sync/<sandbox>.discarded-<timestamp>` in each
of its repositories, then forget the sandbox: its state, its conflicts and its extra checkouts.
The next `oshbx` starts it from the working tree.

#### Scenario: What is kept

- **WHEN** `oshbx discard` runs for a sandbox that holds a tree which differs from the last sync
- **THEN** a ref holds that tree, and the state files, the conflict records and the extra checkouts are gone

#### Scenario: Nothing was pushed

- **WHEN** `oshbx discard` runs for a sandbox nothing was pushed into
- **THEN** nothing is kept, and oshbx says the next session starts it from the working tree

#### Scenario: An orphan branch

- **WHEN** `oshbx discard` runs for a sandbox whose checkout is on a branch without a commit
- **THEN** the tree it holds is kept under the ref

### Requirement: Discard of a sandbox that is gone

When the sandbox no longer exists, `oshbx discard` SHALL say there was nothing left to keep,
remove its state file and the volumes of the synced directories, which nothing uses any more.
The volumes of the agents SHALL stay, and oshbx SHALL name them.

#### Scenario: Gone

- **WHEN** `oshbx discard` runs and OpenShell has no such sandbox
- **THEN** oshbx says so, the state file and the volumes of the synced directories are removed,
  and the volumes of the agents are named

### Requirement: Discard keeps the whole tree of an unknown sandbox

For a sandbox without a state file, `oshbx discard` SHALL keep the whole tree of its project checkout,
compared with the empty tree, under the ref, and then forget the sandbox.

#### Scenario: Then oshbx makes it anew

- **WHEN** `oshbx discard` runs for a sandbox without a state file, and then `oshbx` runs
- **THEN** the tree was kept under a ref, and oshbx creates the sandbox from the working tree

#### Scenario: In the SHA-256 object format

- **WHEN** the repository on the host is in git's SHA-256 object format and `oshbx discard` runs
  for a sandbox without a state file
- **THEN** the tree is kept under a ref, compared with the empty tree of that form

### Requirement: Discard keeps what can be read

A checkout whose tree cannot be read SHALL be named and not kept; the others are kept.
A base tree in the state file that is no tree id, or that the sandbox no longer holds,
SHALL be no reason to keep nothing: the whole tree is kept.

#### Scenario: A base tree that is no tree id

- **WHEN** the state file's base tree is not a tree id and `oshbx discard` runs
- **THEN** the tree the sandbox holds is kept under a ref

#### Scenario: The tree of the last sync is gone from the sandbox

- **WHEN** the sandbox no longer holds the tree of the last sync
- **THEN** `oshbx discard` keeps its whole tree under a ref

#### Scenario: An extra checkout whose host checkout is gone

- **WHEN** `oshbx discard` runs for a sandbox with an extra checkout whose host directory is gone
- **THEN** that checkout is named as not kept, and the sandbox's own state file is dealt with as usual

### Requirement: A discard that cannot start the sandbox

When the sandbox does not start, `oshbx discard` SHALL warn that its work cannot be kept and is dropped,
and forget the sandbox.

#### Scenario: It does not start

- **WHEN** the sandbox does not start and `oshbx discard` runs
- **THEN** oshbx warns that its work is dropped, and the sandbox is forgotten

### Requirement: Halt

`oshbx halt` SHALL stop every oshbx sandbox that is not Stopped, that no session uses, and whose sync lock is free.
At boot it SHALL wait up to 30 seconds for the gateway to answer.

#### Scenario: Unused sandboxes

- **WHEN** `oshbx halt` runs and three oshbx sandboxes are up, none with a session
- **THEN** all three are stopped

#### Scenario: One with a session

- **WHEN** one of them has a session
- **THEN** that one is left running and the others are stopped

#### Scenario: A sandbox being synced

- **WHEN** one of them has its sync lock held by a running command
- **THEN** that one is left alone

#### Scenario: The gateway does not answer

- **WHEN** the gateway has not answered after 30 seconds
- **THEN** oshbx stops and says that the OpenShell gateway does not answer

### Requirement: Listing sandboxes

`oshbx ls` SHALL print one line per oshbx sandbox: its name, a tab, the top level of its checkout, a tab,
and the agents with a session on it, or nothing.
It SHALL read every page of the list, as `oshbx halt` and `oshbx setup` do.

#### Scenario: Sandbox and checkout

- **WHEN** two repositories have a sandbox
- **THEN** `oshbx ls` prints one line for each, with the top level of its checkout as the second field

#### Scenario: A second page

- **WHEN** OpenShell lists its sandboxes on two pages
- **THEN** `oshbx ls` prints the sandboxes of both pages

#### Scenario: A gateway that does not answer

- **WHEN** `oshbx ls` runs and the OpenShell gateway does not answer
- **THEN** oshbx stops and says so, and prints no list

#### Scenario: A session

- **WHEN** a session of the `claude` agent runs on one of them
- **THEN** the third field of its line is `claude`, and stays empty for the other

### Requirement: Prune

`oshbx prune` SHALL delete every sandbox of oshbx that is Stopped, whose sync lock is free, that no session uses,
and whose project checkout and extra checkouts are as the last push or pull left them,
with its state and the volumes of its checkouts.
It SHALL read every page of the list first, and SHALL touch nothing when the gateway does not answer.
Every sandbox it keeps SHALL be named with the command that deals with it.

#### Scenario: Nothing to lose

- **WHEN** a stopped sandbox holds no checkout that differs from its last sync
- **THEN** it is deleted, its state is gone, and oshbx says it was pruned

#### Scenario: Nothing was pushed

- **WHEN** nothing was pushed into a stopped sandbox
- **THEN** it is deleted without being started

#### Scenario: Unsynced work

- **WHEN** the checkout of a stopped sandbox, or that of one of its extra checkouts,
  differs from its last sync or cannot be read
- **THEN** the sandbox is kept, and the message names `oshbx pull` and `openshell sandbox delete`

#### Scenario: A session

- **WHEN** a session uses the sandbox
- **THEN** it is kept, and the message names the agents

#### Scenario: Being synced

- **WHEN** the sync lock of the sandbox is held
- **THEN** it is kept, and the message says another oshbx command syncs it

#### Scenario: Not stopped

- **WHEN** the sandbox is in another phase
- **THEN** it is kept, and the message names the phase

#### Scenario: An unknown sandbox

- **WHEN** the sandbox has no state file
- **THEN** it is kept, and the message names `oshbx discard` and `openshell sandbox delete`

#### Scenario: It does not start

- **WHEN** the sandbox does not start
- **THEN** it is kept, and the message names `openshell sandbox delete`

#### Scenario: A second page

- **WHEN** OpenShell lists its sandboxes on two pages
- **THEN** the sandboxes of both pages are pruned

#### Scenario: The gateway does not answer

- **WHEN** `oshbx prune` runs and the OpenShell gateway does not answer
- **THEN** oshbx stops and says so, and nothing is touched

#### Scenario: A delete that fails

- **WHEN** OpenShell cannot delete a sandbox
- **THEN** oshbx warns with `openshell sandbox delete <name>`, keeps its state, and exits with status 1

### Requirement: Prune forgets a sandbox that is gone

`oshbx prune` SHALL remove the state of a sandbox of oshbx that OpenShell no longer lists,
with the volumes of its checkouts, and SHALL say so.

#### Scenario: A sandbox that is gone

- **WHEN** a sandbox of oshbx is no longer listed
- **THEN** its state is removed, and oshbx says it was forgotten

#### Scenario: It is still there

- **WHEN** a sandbox of oshbx is missing from the list but still exists, or a command syncs it
- **THEN** its state stays
