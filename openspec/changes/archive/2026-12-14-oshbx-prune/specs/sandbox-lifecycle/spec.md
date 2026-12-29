## ADDED Requirements

### Requirement: Prune

`oshbx prune` SHALL delete every sandbox of oshbx that is in phase Stopped,
whose sync lock is free and that no session uses.
The project checkout and the extra checkouts must be as the last push or pull left them.
The delete takes the state of the sandbox and the volumes of its checkouts.
It SHALL read every page of the list first, and SHALL do nothing when the gateway doesn't answer.
For every sandbox it keeps, oshbx SHALL give the command that deals with it.

#### Scenario: Nothing to lose

- **WHEN** a stopped sandbox has no checkout that differs from its last sync
- **THEN** oshbx deletes it and its state, and says that it pruned the sandbox

#### Scenario: No push

- **WHEN** oshbx never pushed into a stopped sandbox
- **THEN** oshbx deletes it without starting it

#### Scenario: Unsynced work

- **WHEN** the checkout of a stopped sandbox, or that of one of its extra checkouts,
  differs from its last sync or is unreadable
- **THEN** oshbx keeps the sandbox, and the message gives `oshbx pull` and `openshell sandbox delete`

#### Scenario: A session

- **WHEN** a session uses the sandbox
- **THEN** oshbx keeps it, and the message gives the agents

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

`oshbx prune` SHALL remove the state of a sandbox of oshbx that OpenShell no longer lists,
with the volumes of its checkouts, and SHALL say so.

#### Scenario: A sandbox that no longer exists

- **WHEN** a sandbox of oshbx is no longer listed
- **THEN** oshbx removes its state, and says that it forgot the sandbox

#### Scenario: It's still there

- **WHEN** a sandbox of oshbx is missing from the list but still exists, or a command syncs it
- **THEN** its state stays
