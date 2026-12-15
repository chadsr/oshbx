## ADDED Requirements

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
