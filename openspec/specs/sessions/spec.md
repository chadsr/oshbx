# sessions Specification

## Purpose

One run of an agent: what happens before it starts and after it ends,
the locks that keep commands and sessions from working against each other,
and several agents side by side in one sandbox.

## Requirements

### Requirement: The sequence of a session

A session SHALL take its locks, run the `session_pre` hooks, bring the sandbox up to date, push, release the sync lock,
and run the agent in the sandbox with the directory the user named as its working directory.
That directory SHALL be made first when the upload left it out, as one that is gitignored or empty.
At the end it SHALL pull and stop the sandbox.

#### Scenario: In that order

- **WHEN** `oshbx` runs
- **THEN** the hooks run before anything is built, the push ends before the agent starts,
  and the pull runs after the agent ends

#### Scenario: A directory the upload does not send

- **WHEN** a session starts in a directory that the upload does not send, because it is gitignored or empty
- **THEN** the directory is made in the sandbox, and the agent runs in it

### Requirement: The sandbox is brought up to date

Before the push, a session SHALL check that the profiles are as `oshbx setup` left them,
that the gateway runs the compute driver of the plugin that is on, when the plugin names one,
that the command of that compute driver is there, that the image is current, and that the sandbox exists, runs,
and matches its layout marker.

#### Scenario: A profile changed

- **WHEN** a profile changed or was added since the last `oshbx setup`
- **THEN** the session stops before the sandbox is touched and says to run `oshbx setup`

#### Scenario: No Docker

- **WHEN** the `docker` command is not found
- **THEN** the session stops and says `docker not found`

#### Scenario: No compute driver

- **WHEN** the command of another compute driver that is on is not found
- **THEN** the session stops and says `<compute driver> not found`

#### Scenario: Another compute driver on the gateway

- **WHEN** the plugin that is on names a compute driver, and the gateway runs another
- **THEN** the session stops before the sandbox is touched and names the two and their fix

#### Scenario: The gateway does not say

- **WHEN** the gateway does not say which compute driver it runs
- **THEN** the session goes on

### Requirement: Pull at exit

When the agent ends, whatever its exit status, oshbx SHALL pull before it exits.
A pull that fails SHALL name the command that brings the work back.

#### Scenario: The pull fails at exit

- **WHEN** the agent ended and the pull at exit fails
- **THEN** oshbx prints that the work is still in the sandbox, with `oshbx pull <dir>` to retry with

#### Scenario: The lock is held at exit

- **WHEN** the agent ends and another command holds the sync lock for a minute
- **THEN** oshbx says the work is still in the sandbox, names `oshbx stop <dir>`,
  and leaves the sandbox running for that command

### Requirement: The sync lock

Every command SHALL hold the sync lock, `<sandbox>.sync.lock`, for its whole run.
A session SHALL hold it while it starts and while it pulls at exit, and release it while the agent runs.
A command that finds it held SHALL wait up to 60 seconds, then stop and say so.

#### Scenario: A sync in flight

- **WHEN** `oshbx pull` runs while another command holds the sync lock
- **THEN** it waits, and runs once the lock is free

#### Scenario: Held for a minute

- **WHEN** the sync lock is still held after 60 seconds
- **THEN** oshbx stops and says another command has held the lock for a minute

#### Scenario: A folder that cannot be written

- **WHEN** a lock file cannot be opened in the state folder
- **THEN** oshbx stops at once and says so

### Requirement: The session lock

A session SHALL hold the lock `<sandbox>.<agent>.<pid>.lock` for its whole life, and remove it when it ends.
It SHALL take it under the sync lock,
so that a session which waits holds no lock of its own and is not taken for one that runs.
Stale unlocked session lock files SHALL be swept under the sync lock.

#### Scenario: A session runs

- **WHEN** a session of the agent `claude` runs
- **THEN** `<sandbox>.claude.<pid>.lock` is held for as long as the agent runs, and removed when it ends

### Requirement: Multiple sessions of the same agent

A second session of the same agent on the same repository SHALL join the running sandbox under the same rules
as another agent: it pulls without uploading, never rebuilds nor replaces,
and leaves the sandbox up while the first session still runs.

#### Scenario: The same agent twice

- **WHEN** `oshbx claude` runs while a session of the `claude` agent runs on that repository
- **THEN** oshbx pulls, makes no upload, starts the second `claude` session in the same sandbox,
  and only the last session out stops the sandbox

### Requirement: oshbx pull runs alongside a session

`oshbx pull` SHALL run alongside a session.
It takes the sync lock alone, and SHALL NOT stop the sandbox at its end while a session runs on it.

#### Scenario: Work comes back meanwhile

- **WHEN** `oshbx pull` runs while the agent's interface is up
- **THEN** the work of the agent comes back, the sandbox stays up, and the pull at exit brings the rest

### Requirement: Commands refused under a live session

`push`, `stop`, `rebuild` and `discard` SHALL stop, right after they take the sync lock,
while any session runs on that sandbox.
The message SHALL name the agents that run.

#### Scenario: A push under a session

- **WHEN** `oshbx push` runs while a session runs on that sandbox
- **THEN** the push stops, nothing is uploaded, and the message names the agent of the session

### Requirement: Joining a running sandbox

A session that finds another session running on the sandbox SHALL join it: it pulls,
then starts its agent in the same sandbox.
It SHALL NOT upload the tree again, so the edits of the running session stay.
When it stops before its agent runs, the sandbox SHALL be left to the session that runs.

#### Scenario: Side by side

- **WHEN** `oshbx claude` runs while a session of the `opencode` agent is up
- **THEN** oshbx pulls, makes no upload, and starts the `claude` agent in the same sandbox

#### Scenario: A pull that fails

- **WHEN** `oshbx claude` runs while a session of the `opencode` agent is up, and the pull it begins with fails
- **THEN** oshbx stops, and the sandbox is not stopped under the session that runs

### Requirement: A joining session never rebuilds or replaces

A joining session SHALL NOT build the image again nor replace the sandbox.
When either would be needed, it SHALL stop and name the session that runs.

#### Scenario: The image changed

- **WHEN** a file of a layer changed since the image was built and `oshbx claude` runs while another session is up
- **THEN** oshbx stops, and the message names the session that runs

### Requirement: Leaving

Each session SHALL pull when it ends.
The last one out SHALL stop the sandbox.
A session that ends while another runs SHALL leave the sandbox running.

#### Scenario: The first to quit

- **WHEN** one of two sessions ends
- **THEN** it pulls, and the sandbox stays up

#### Scenario: The last to quit

- **WHEN** the second session ends
- **THEN** it pulls and stops the sandbox

### Requirement: Switching agents

A session that starts once the other agent's session ended SHALL see the tree as the host has it,
since that session pulled at its exit.

#### Scenario: The other agent

- **WHEN** the `claude` agent's session starts after a session of the `opencode` agent ended
- **THEN** it sees every edit the `opencode` agent made

### Requirement: A failed start stops the sandbox

When a step before the agent runs fails, oshbx SHALL stop the sandbox before it exits.

#### Scenario: The image does not pass its check

- **WHEN** the check of the image fails as a session starts
- **THEN** no sandbox is left running

### Requirement: The scratch folder

oshbx SHALL keep its scratch files in a directory under `${TMPDIR:-/tmp}/oshbx`,
removed at exit unless a step asked to keep it.
One scratch directory SHALL serve a command, whatever the number of its extra checkouts.
When that folder belongs to another user, or is writable by others, oshbx SHALL stop.

#### Scenario: Writable by others

- **WHEN** `${TMPDIR:-/tmp}/oshbx` can be written by another user
- **THEN** oshbx stops and says so

#### Scenario: Removed at exit

- **WHEN** a command ends and no step asked to keep the scratch directory
- **THEN** the directory is gone

#### Scenario: Extra checkouts only

- **WHEN** a pull has nothing to pull from the project and pulls an extra checkout
- **THEN** one scratch directory was made, and it is gone at exit

#### Scenario: A relative TMPDIR

- **WHEN** `TMPDIR` is a relative path
- **THEN** the scratch directory is made under that directory, taken from where oshbx was started,
  and nothing is left in the repository

### Requirement: Agents are not isolated from each other

The agents on a sandbox SHALL share one image, one policy and one HOME.
One can run the binary of another or edit its configuration, and each can steer the others through files in the tree,
such as `CLAUDE.md` or `AGENTS.md`.
The README SHALL say so.

#### Scenario: The README says so

- **WHEN** the README's section on sessions is read
- **THEN** it states that the agents of a sandbox are not isolated from each other

### Requirement: Nothing syncs on its own

oshbx SHALL NOT sync while the agent runs.
Edits made on the host reach the sandbox at the next start that pushes.
`oshbx pull` in another terminal brings work back meanwhile.

#### Scenario: An edit on the host during a session

- **WHEN** the host edits a file while a session runs
- **THEN** the agent does not see it until a session starts that pushes
