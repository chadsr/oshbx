# extra-checkouts Specification (Delta)

## Purpose

Checkouts besides the project that a plugin declares, such as a store a repository refers to. Each is synced in and out like the project, with a state file and a lock of its own.

## ADDED Requirements

### Requirement: Declaring an extra checkout

A plugin SHALL declare extra checkouts in its `checkouts` hook, which prints one line per checkout: an id, a tab, the host directory, a tab, the sandbox directory. The hook is captured and never fatal.

#### Scenario: A declared checkout is synced

- **WHEN** a plugin declares a checkout and `oshbx push` runs
- **THEN** that checkout is pushed after the project, and its edits come back with the pull

### Requirement: Lines are checked

oshbx SHALL leave out, with a warning, a line whose id does not match `^[A-Za-z0-9][A-Za-z0-9-]*$`, whose host directory is not inside a git checkout, whose sandbox directory is not directly below `/sandbox/`, since a directory inside one the agent can move is not protected, or which holds `.` or `..`, that overlaps the project, or whose sandbox directory is that of another checkout.

#### Scenario: A line that does not pass

- **WHEN** a `checkouts` hook prints one line that does not pass and one that does
- **THEN** oshbx warns, leaves the first out, and syncs the second

### Requirement: A failing hook is a warning

A `checkouts` hook that fails, or names a checkout it cannot resolve, SHALL be a warning: the push goes on without its checkouts.

#### Scenario: The hook fails

- **WHEN** a `checkouts` hook returns 1
- **THEN** oshbx warns, and the push goes on without its checkouts

#### Scenario: Nothing resolved

- **WHEN** a plugin asks a tool on the host about a store and the tool prints nothing
- **THEN** oshbx warns, leaves the store out, and the project is pushed

### Requirement: State file and lock

Each extra checkout SHALL have a state file `<sandbox>.<plugin>-<id>.env`, which names its sandbox directory, and a lock `<plugin>-<id>.lock`. One sync per plugin and id SHALL run at a time, whatever the sandbox: two sandboxes may declare the same checkout.

#### Scenario: The lock is held

- **WHEN** a push finds the lock of an extra checkout held
- **THEN** it says that the checkout is being synced by another session

#### Scenario: A state file that names no sandbox directory

- **WHEN** the state file of an extra checkout has no `target=` line
- **THEN** oshbx refuses it, the file stays, and the message says what to do

#### Scenario: An empty state file

- **WHEN** the state file of an extra checkout is empty, as one left behind by a sandbox that was cleared
- **THEN** `oshbx pull` and `oshbx stop` skip that checkout, and nothing blocks

### Requirement: Synced like the project

Extra checkouts SHALL be pushed after the project and pulled like it. The `push_post` hooks SHALL never run for one. The push of an extra checkout SHALL take the commit of the last sync from its own pull, never from the project's.

#### Scenario: A store of its own

- **WHEN** a push runs with an extra checkout
- **THEN** the project is pushed with its hooks, then the checkout is pushed without them

### Requirement: Only a push, a rebuild and a session read what the hooks find

Only `push`, `rebuild` and a session SHALL run the `checkouts` hooks. `pull`, `stop` and `discard` SHALL NOT.

#### Scenario: Pull, stop and discard

- **WHEN** `oshbx pull`, `oshbx stop` or `oshbx discard` runs
- **THEN** no `checkouts` hook runs

### Requirement: A host checkout that is gone

When the host checkout of an extra checkout is gone, oshbx SHALL warn, leave the work in the sandbox and keep the state file. The other checkouts SHALL still be pulled.

#### Scenario: One of two is gone

- **WHEN** `oshbx pull` runs and the host checkout of one extra checkout is gone
- **THEN** oshbx warns for that one, and the other is pulled

### Requirement: Not replaced while a host checkout is gone

oshbx SHALL NOT replace a sandbox while the host checkout of one of its extra checkouts is gone, since it cannot tell whether that checkout holds work that was not pulled.

#### Scenario: A replacement refused

- **WHEN** a sandbox must be replaced and the host checkout of an extra checkout is gone
- **THEN** nothing is deleted and the message names the two ways out
