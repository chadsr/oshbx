# Spec Delta

## ADDED Requirements

### Requirement: More than one session of the same harness

A second session of the same harness on the same repository SHALL join the running sandbox under the same rules
as another harness.
It pulls without uploading and never rebuilds nor replaces the sandbox.
It leaves the sandbox up while the first session still runs.

#### Scenario: The same harness twice

- **WHEN** `oshbx claude` runs while a session of the `claude` harness runs on that repository
- **THEN** oshbx pulls without an upload and starts the second `claude` session in the same sandbox,
  and the last session out stops the sandbox

### Requirement: Switching harnesses

A session that starts once the other harness's session ended SHALL see the tree as the host has it,
since that session pulled at its exit.

#### Scenario: The other harness

- **WHEN** the session of the `claude` harness starts after a session of the `opencode` harness ended
- **THEN** it sees every edit made in the `opencode` session

## MODIFIED Requirements

### Requirement: The sequence of a session

A session SHALL take its locks, run the `session_pre` hooks and bring the sandbox up to date.
Then it SHALL push, release the sync lock and run the harness in the sandbox.
The directory the user named is its working directory. oshbx SHALL make that directory first
when the upload left it out, as one that is gitignored or empty.
At the end it SHALL pull and stop the sandbox.

#### Scenario: In that order

- **WHEN** `oshbx` runs
- **THEN** the hooks run before oshbx builds anything, the push ends before the harness starts,
  and the pull runs after the harness ends

#### Scenario: A directory the upload doesn't send

- **WHEN** a session starts in a directory that the upload doesn't send, because it's gitignored or empty
- **THEN** oshbx makes the directory in the sandbox, and the harness runs in it

### Requirement: Pull at exit

When the harness ends, whatever its exit status, oshbx SHALL pull before it exits.
A pull that fails SHALL name the command that brings the work back.

#### Scenario: The pull fails at exit

- **WHEN** the harness ended and the pull at exit fails
- **THEN** oshbx prints that the work is still in the sandbox, with `oshbx pull <dir>` to retry with

#### Scenario: Another command holds the lock at exit

- **WHEN** the harness ends and another command holds the sync lock for a minute
- **THEN** oshbx says the work is still in the sandbox and names `oshbx stop <dir>`,
  and leaves the sandbox running for that command

### Requirement: The sync lock

Every command SHALL hold the sync lock, `<sandbox>.sync.lock`, for its whole run.
A session SHALL hold it while it starts and while it pulls at exit, and release it while the harness runs.
A command that finds the lock taken SHALL wait up to 60 seconds, then stop and say so.

#### Scenario: A sync in flight

- **WHEN** `oshbx pull` runs while another command holds the sync lock
- **THEN** it waits, and runs once the lock is free

#### Scenario: Held for a minute

- **WHEN** the sync lock is still held after 60 seconds
- **THEN** oshbx stops and says another command has held the lock for a minute

#### Scenario: A folder without write access

- **WHEN** oshbx can't open a lock file in the state folder
- **THEN** oshbx stops at once and says so

### Requirement: The session lock

A session SHALL hold the lock `<sandbox>.<harness>.<pid>.lock` for its whole run, and remove it when it ends.
It SHALL take it under the sync lock.
That way a session which waits has no lock of its own and isn't taken for one
that runs. oshbx SHALL sweep stale unlocked session lock files under the sync lock.

#### Scenario: A session runs

- **WHEN** a session of the harness `claude` runs
- **THEN** the session holds `<sandbox>.claude.<pid>.lock` for as long as the harness runs, and removes it when it ends

### Requirement: oshbx pull runs alongside a session

`oshbx pull` SHALL run alongside a session.
It takes the sync lock alone, and SHALL NOT stop the sandbox at its end while a session runs on it.

#### Scenario: Work comes back meanwhile

- **WHEN** `oshbx pull` runs while a harness's interface is up
- **THEN** the work of the agent comes back and the sandbox stays up.
  The pull at exit brings the rest

### Requirement: Commands refused under a live session

`push`, `stop`, `rebuild` and `discard` SHALL stop, right after they take the sync lock,
while any session runs on that sandbox.
The message SHALL name the harnesses that run.

#### Scenario: A push under a session

- **WHEN** `oshbx push` runs while a session runs on that sandbox
- **THEN** the push stops without an upload, and the message gives the harness of the session

### Requirement: Joining a running sandbox

A session that finds another session running on the sandbox SHALL join it: it pulls,
then starts its harness in the same sandbox.
It SHALL NOT upload the tree again, so the edits of the running session stay.
A path that `--with` names SHALL NOT be sent either, and oshbx SHALL say so before the harness starts.
When it stops before its harness runs, the session that runs SHALL keep the sandbox.

#### Scenario: Side by side

- **WHEN** `oshbx claude` runs while a session of the `opencode` harness is up
- **THEN** oshbx pulls without an upload and starts the `claude` harness in the same sandbox

#### Scenario: With the with flag

- **WHEN** `oshbx --with .env claude` runs while a session of the `opencode` harness is up
- **THEN** oshbx pulls and starts `claude` in the same sandbox without sending `.env`,
  and says so before `claude` starts

#### Scenario: A pull that fails

- **WHEN** `oshbx claude` runs while a session of the `opencode` harness is up, and the pull it begins with fails
- **THEN** oshbx stops, and the sandbox isn't stopped under the session that runs

### Requirement: A failed start stops the sandbox

When a step before the harness runs fails, oshbx SHALL stop the sandbox before it exits.

#### Scenario: The image doesn't pass its check

- **WHEN** the check of the image fails as a session starts
- **THEN** the session ends with the sandbox stopped

### Requirement: Harnesses aren't isolated from each other

The harnesses on a sandbox SHALL share one image, one policy, and one HOME.
One can run the binary of another or edit its configuration, and each can steer the others through files in the tree,
such as `CLAUDE.md` or `AGENTS.md`.
The README SHALL say so.

#### Scenario: The README says so

- **WHEN** a user reads the README's section on sessions
- **THEN** it states that the harnesses of a sandbox aren't isolated from each other

### Requirement: No automatic sync

oshbx SHALL NOT sync while the harness runs.
Edits made on the host arrive in the sandbox at the next start that pushes.
`oshbx pull` in another terminal brings work back meanwhile.

#### Scenario: An edit on the host during a session

- **WHEN** the host edits a file while a session runs
- **THEN** the agent doesn't see it until a session starts that pushes

## REMOVED Requirements

### Requirement: More than one session of the same agent

**Reason**: A session runs a harness, and the agent works in it.
The requirement says the same under its new name, with its scenario named for the harness too.

**Migration**: None.
`More than one session of the same harness` replaces it.

### Requirement: Switching agents

**Reason**: A session runs a harness, and the agent works in it.
The requirement says the same under its new name, with its scenario named for the harness too.

**Migration**: None.
`Switching harnesses` replaces it.

## RENAMED Requirements

- FROM: `### Requirement: Agents aren't isolated from each other`
- TO: `### Requirement: Harnesses aren't isolated from each other`
