# Spec Delta

## ADDED Requirements

### Requirement: One sandbox for every harness that is on

A repository SHALL have one sandbox, whatever the number of harnesses that are on.
The image of the sandbox contains every harness that is on, and `push`, `pull`, `stop`,
`rebuild` and `discard` act on that sandbox alone.

#### Scenario: Harnesses that share the sandbox

- **WHEN** two harnesses are on and `oshbx push` runs for a repository
- **THEN** one sandbox receives the push, and its image contains both harnesses

## MODIFIED Requirements

### Requirement: The layout marker

At creation oshbx SHALL write a marker in the sandbox: oshbx's layout and the image.
The marker also has a hash of the volumes the plugins declare,
of the policy and of the profiles. oshbx SHALL leave the volumes of the synced directories out of that hash.
A volume that is no longer needed is no reason to replace a sandbox. oshbx SHALL replace a sandbox whose marker differs
from the one it computes at the next start.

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

### Requirement: Discard of a sandbox that no longer exists

When the sandbox no longer exists, `oshbx discard` SHALL say there was nothing left to keep.
It SHALL remove the state file and the volumes of the synced directories, which nothing uses any more.
The volumes that plugins persist SHALL stay, and oshbx SHALL name them.

#### Scenario: Gone

- **WHEN** `oshbx discard` runs and OpenShell has no such sandbox
- **THEN** oshbx says so.
  It removes the state file and the volumes of the synced directories, and gives the volumes that plugins persist

### Requirement: Listing sandboxes

`oshbx ls` SHALL print one line per oshbx sandbox.
The fields are separated by tabs.
First comes the name of the sandbox, then the top level of its checkout.
Then come the harnesses with a session on it, or nothing.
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

`oshbx prune` SHALL delete every sandbox of oshbx that is in phase Stopped,
whose sync lock is free and that no session uses.
Its project checkout and extra checkouts must be as the last push or pull left them.
The sandbox goes with its state and the volumes of its checkouts.
It SHALL read every page of the list first, and SHALL do nothing when the gateway doesn't answer.
For every sandbox it keeps, oshbx SHALL give the command that deals with it.

#### Scenario: Nothing to lose

- **WHEN** a stopped sandbox has no checkout that differs from its last sync
- **THEN** oshbx deletes it and its state, and says that it pruned the sandbox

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

## REMOVED Requirements

### Requirement: One sandbox per repository

**Reason**: Its scenario was named for the agents, a word that now means the AI at work alone.

**Migration**: None.
`One sandbox for every harness that is on` says the same.
