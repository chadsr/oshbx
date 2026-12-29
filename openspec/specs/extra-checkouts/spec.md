# extra-checkouts Specification

## Purpose

Checkouts besides the project that a plugin declares,
such as a store a repository refers to. oshbx syncs each in and out like the project, with a state file,
and a lock of its own.

## Requirements

### Requirement: Declaring an extra checkout

A plugin SHALL declare extra checkouts in its `checkouts` hook.
The hook prints one line per checkout with an id, a tab, the host directory, a tab,
and the sandbox directory. oshbx captures the hook, which is never fatal.

#### Scenario: Syncing a declared checkout

- **WHEN** a plugin declares a checkout and `oshbx push` runs
- **THEN** oshbx pushes that checkout after the project, and its edits come back with the pull

### Requirement: Checks on lines

oshbx SHALL leave out, with a warning, a line whose id doesn't match `^[A-Za-z0-9][A-Za-z0-9-]*$`,
or whose host directory isn't inside a git checkout.
It SHALL leave out a line whose sandbox directory isn't directly below `/sandbox/` too.
A directory inside one the agent can move has no protection. oshbx SHALL also leave out a line that holds `.` or `..`,
overlaps the project, or whose sandbox directory is that of another checkout.

#### Scenario: A line that doesn't pass

- **WHEN** a `checkouts` hook prints one line that doesn't pass and one that does
- **THEN** oshbx warns, leaves the first out, and syncs the second

### Requirement: A failing hook is a warning

A `checkouts` hook that fails, or names a checkout it can't resolve, SHALL be a warning:
the push goes on without its checkouts.

#### Scenario: The hook fails

- **WHEN** a `checkouts` hook returns 1
- **THEN** oshbx warns, and the push goes on without its checkouts

#### Scenario: A tool without an answer

- **WHEN** a plugin queries a tool on the host about a store and the tool doesn't answer
- **THEN** oshbx warns, leaves the store out, and pushes the project

### Requirement: State file and lock

Each extra checkout SHALL have a state file `<sandbox>.<plugin>-<id>.env`, which gives its sandbox directory,
and a lock `<plugin>-<id>.lock`.
One sync per plugin and id SHALL run at a time, whatever the sandbox: two sandboxes may declare the same checkout.

#### Scenario: Another session holds the lock

- **WHEN** a push finds the lock of an extra checkout held
- **THEN** it says that another session is syncing the checkout

#### Scenario: A state file without a sandbox directory

- **WHEN** the state file of an extra checkout has no `target=` line
- **THEN** oshbx refuses it, the file stays, and the message says what to do

#### Scenario: An empty state file

- **WHEN** the state file of an extra checkout is empty, as one that remains after the clearing of a sandbox
- **THEN** `oshbx pull` and `oshbx stop` skip that checkout, and nothing blocks

### Requirement: Synced like the project

oshbx SHALL push extra checkouts after the project and pull them like it.
The `push_post` hooks SHALL never run for one.
The push of an extra checkout SHALL take the commit of the last sync from its own pull.
The commit of the project's pull SHALL NOT be its base.

#### Scenario: A store of its own

- **WHEN** a push runs with an extra checkout
- **THEN** oshbx pushes the project with its hooks, then the checkout without them

### Requirement: The commands that run the `checkouts` hooks

The `checkouts` hooks SHALL run in `push`, `rebuild` and a session, and in no other command.
`pull`, `stop` and `discard` SHALL NOT.

#### Scenario: Pull, stop, and discard

- **WHEN** `oshbx pull`, `oshbx stop` or `oshbx discard` runs
- **THEN** no `checkouts` hook runs

### Requirement: A missing host checkout

When the host checkout of an extra checkout no longer exists, oshbx SHALL warn,
leave the work in the sandbox and keep the state file. oshbx SHALL still pull the other checkouts.

#### Scenario: One of two is missing

- **WHEN** `oshbx pull` runs and the host checkout of one extra checkout no longer exists
- **THEN** oshbx warns for that one and pulls the other

### Requirement: No replacement while a host checkout is missing

oshbx SHALL NOT replace a sandbox while the host checkout of one of its extra checkouts no longer exists.
It can't tell then whether that checkout holds work that wasn't pulled.

#### Scenario: A replacement refused

- **WHEN** oshbx must replace a sandbox and the host checkout of an extra checkout no longer exists
- **THEN** oshbx doesn't delete anything, and the message gives the two ways out

### Requirement: A pull from the directory of a checkout

`oshbx pull` run in a directory on the host that sandboxes sync as an extra checkout SHALL pull
that checkout from the sandboxes that sync it.
It pulls from them one after the other.
It SHALL pull that checkout alone: the project checkout of those sandboxes SHALL NOT be pulled.
A directory with a state file of its own SHALL be pulled from its sandbox too, as for any repository.

#### Scenario: Sandboxes that sync the checkout

- **WHEN** `oshbx pull` runs in a directory on the host that sandboxes sync as an extra checkout,
  with edits of it in more than one of them
- **THEN** the edits of all of them come back, and the project checkout of none of them is pulled

#### Scenario: A directory with a sandbox of its own

- **WHEN** `oshbx pull` runs in a directory that has a sandbox of its own and that another sandbox syncs
  as an extra checkout
- **THEN** oshbx pulls from both

### Requirement: The sandboxes are left as they were found

A pull from the directory of a checkout SHALL leave each sandbox as it found it.
One that runs SHALL NOT be stopped.
One that was stopped, and that the pull starts to read, SHALL be stopped again once the pull is over.

#### Scenario: A sandbox that runs

- **WHEN** `oshbx pull` runs in that directory and a session runs on a sandbox that syncs it
- **THEN** the checkout is pulled from that sandbox alongside the session, and the sandbox isn't stopped

#### Scenario: A sandbox that was stopped

- **WHEN** `oshbx pull` runs in that directory and a sandbox that syncs it was stopped
- **THEN** the pull starts it and pulls the checkout, then stops it again

### Requirement: A pull that fails for one sandbox

A pull that fails for one sandbox SHALL NOT keep oshbx from pulling from the others. oshbx SHALL exit with a status
other than 0.
The messages of that pull SHALL give the project of the sandbox, where its `oshbx discard` runs.

#### Scenario: One of two fails

- **WHEN** `oshbx pull` runs in that directory and the pull fails for one of the sandboxes that sync it
- **THEN** oshbx pulls from the other and exits with a status other than 0,
  and its message gives the project of the sandbox that failed

### Requirement: The other commands in that directory

`oshbx push`, `stop`, `rebuild` and `discard` run in the directory of an extra checkout SHALL act on a sandbox of the
directory's own alone.
They act the same way in any repository.

#### Scenario: Stop in the directory of a checkout

- **WHEN** `oshbx stop` runs in a directory that sandboxes sync as an extra checkout and that has no sandbox of its own
- **THEN** none of those sandboxes is stopped
