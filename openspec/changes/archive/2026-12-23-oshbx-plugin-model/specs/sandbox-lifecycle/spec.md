# Spec Delta

## ADDED Requirements

### Requirement: Discard saves first

`oshbx discard` SHALL save each directory the plugins persist or cache before it forgets the sandbox.
When such a save fails there, oshbx SHALL print one line and go on.
The line says the last copy remains and doesn't give a command: the user gives the sandbox up.
`oshbx discard --state` SHALL run without a save.

#### Scenario: A save that fails

- **WHEN** a save fails while `oshbx discard` runs
- **THEN** oshbx prints one line that says the last copy remains, without a command, and forgets the sandbox

## MODIFIED Requirements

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
