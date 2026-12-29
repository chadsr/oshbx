# Spec Delta

## ADDED Requirements

### Requirement: Discard keeps the commits

The ref that `oshbx discard` keeps SHALL hold a commit whose parent is the last commit of the checkout.
That way `git log` and `git show` reach the commits of the sandbox with their messages.
When the checkout has no commit, the ref SHALL hold the tree alone.

#### Scenario: The commits of the sandbox

- **WHEN** `oshbx discard` runs for a sandbox that committed on its branch and whose tree differs from the last sync
- **THEN** the parent of the commit under the ref is the last commit of the sandbox,
  and `git log` lists it with its message

## MODIFIED Requirements

### Requirement: Not replaced with unsynced work

oshbx SHALL NOT replace a sandbox that has work which wasn't pulled back, or that is unreadable,
nor one with an extra checkout in that state.
A stash, and a branch whose commits aren't in `HEAD`, SHALL count as work that wasn't pulled back.
It SHALL name `oshbx pull` and `oshbx discard` as the two ways out.
When it kept the sandbox for a stash or such a branch,
the message SHALL name them and say that `oshbx pull` doesn't bring them.

#### Scenario: Unsynced work

- **WHEN** oshbx must replace the sandbox and it has work that wasn't pulled
- **THEN** oshbx doesn't delete anything and names the two ways out

#### Scenario: Nothing to lose

- **WHEN** the sandbox doesn't start and has no unsynced work
- **THEN** it's replaced

#### Scenario: An unreadable extra checkout

- **WHEN** oshbx must replace a sandbox whose project checkout has no push
  and whose extra checkout has an unreadable tree
- **THEN** oshbx doesn't delete anything, and the message gives that checkout and the two ways out

#### Scenario: A stash

- **WHEN** the agent stashed an edit and oshbx must replace the sandbox
- **THEN** oshbx doesn't delete anything, and the message gives the stash and says that `oshbx pull` doesn't bring it

#### Scenario: A branch not merged

- **WHEN** the agent committed on a branch it switched away from and oshbx must replace the sandbox
- **THEN** oshbx doesn't delete anything, and the message gives the branch and says that `oshbx pull` doesn't bring it

### Requirement: Prune

`oshbx prune` SHALL delete every sandbox of oshbx that is in phase Stopped,
whose sync lock is free and that no session uses.
Its project checkout and extra checkouts SHALL be as the last push or pull left them.
The state goes with it.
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

- **WHEN** the checkout of a stopped sandbox, or that of one of its extra checkouts, differs from its last sync
- **AND** it holds a stash or a branch whose commits aren't in `HEAD`, or is unreadable
- **THEN** oshbx keeps the sandbox, and the message gives `oshbx pull` and `openshell sandbox delete`.
  For a stash or such a branch, it names them and says that `oshbx pull` doesn't bring them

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
