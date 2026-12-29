# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: The layout marker

At creation oshbx SHALL write a marker in the sandbox: oshbx's layout and the image.
The marker also has a hash of the volumes the plugins mount,
of the policy and of the profiles. oshbx SHALL replace a sandbox whose marker differs from the one it computes at the
next start.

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

### Requirement: Discard keeps a copy first

`oshbx discard` SHALL keep what the sandbox still contains under `refs/oshbx-sync/<sandbox>.discarded-<timestamp>` in
each of its repositories.
It SHALL then forget the sandbox with everything oshbx recorded for it, the saved state of the plugins alone excepted.
The next `oshbx` starts it from the working tree.

#### Scenario: What's kept

- **WHEN** `oshbx discard` runs for a sandbox whose tree differs from the last sync
- **THEN** a ref contains that tree, and the state files, the conflict records and the extra checkouts no longer exist

#### Scenario: The saved state

- **WHEN** `oshbx discard` runs for a sandbox with saved state
- **THEN** the saved state stays

#### Scenario: No push

- **WHEN** `oshbx discard` runs for a sandbox without a push
- **THEN** oshbx doesn't keep anything, and says that the next session starts the sandbox from the working tree

#### Scenario: An orphan branch

- **WHEN** `oshbx discard` runs for a sandbox whose checkout is on a branch without a commit
- **THEN** oshbx keeps the tree of that checkout under the ref

### Requirement: Discard of a sandbox that no longer exists

When the sandbox no longer exists, `oshbx discard` SHALL say there was nothing left to keep and remove its state file.
The state oshbx saved for the plugins SHALL stay, and oshbx SHALL name it.

#### Scenario: Gone

- **WHEN** `oshbx discard` runs and OpenShell has no such sandbox
- **THEN** oshbx says so.
  It removes the state file, and gives the saved state of the sandbox

### Requirement: Prune

`oshbx prune` SHALL delete every sandbox of oshbx that is in phase Stopped,
whose sync lock is free and that no session uses.
Its project checkout and extra checkouts must be as the last push or pull left them.
The sandbox goes with its state.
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
  differs from its last sync or is unreadable
- **THEN** oshbx keeps the sandbox, and the message gives `oshbx pull` and `openshell sandbox delete`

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
