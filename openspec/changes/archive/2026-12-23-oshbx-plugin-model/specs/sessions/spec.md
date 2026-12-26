# Spec Delta

## MODIFIED Requirements

### Requirement: The sync lock

Every command SHALL hold the sync lock, `<sandbox>.sync.lock`, for its whole run,
and SHALL NOT remove the file of a lock it holds.
A session SHALL hold it while it starts and while it pulls at exit, and release it while the harness runs.
A command that finds the lock taken SHALL wait up to 60 seconds, then stop and say so.
`oshbx halt`, which takes the lock of one sandbox after another, SHALL warn and go on to the next when it can't.

#### Scenario: A sync in flight

- **WHEN** `oshbx pull` runs while another command holds the sync lock
- **THEN** it waits, and runs once the lock is free

#### Scenario: Held for a minute

- **WHEN** the sync lock is still held after 60 seconds
- **THEN** oshbx stops and says another command has held the lock for a minute

#### Scenario: A folder without write access

- **WHEN** a command but `halt` can't open a lock file in the state folder
- **THEN** it stops at once and says so

#### Scenario: The state forgotten

- **WHEN** `oshbx prune` forgets the state of a sandbox while it holds the sync lock
- **THEN** the lock file stays until the command ends, and the next command takes it as usual

#### Scenario: halt goes on

- **WHEN** `oshbx halt` runs and can't open the lock file of one of two sandboxes
- **THEN** it warns with the remedy for that one and stops the other, with status 1
