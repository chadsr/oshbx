# pull-recovery Specification (Delta)

## Purpose

A pull can stop short when a signal or a power loss cuts it.
It also stops short when its write stops or when oshbx can't record its state.
A sandbox can also disappear before a pull.
The work of the host is never lost and the next pull offers the work of the sandbox again.

## ADDED Requirements

### Requirement: The next pull finishes an interrupted one

The next pull SHALL go on with a pull that a signal or a power loss cut short.
That pull SHALL start from the tree the earlier one started from, the one kept under `refs/oshbx-sync/<sandbox>.host`,
never from text the earlier one wrote.

#### Scenario: Something is missing

- **WHEN** a signal interrupted a pull after it wrote some files, and the user runs `oshbx pull` again
- **THEN** the pull goes on from where the first one stopped and brings what's missing

#### Scenario: The agent went on

- **WHEN** the sandbox changed again after the interruption
- **THEN** the next pull fits what came later onto what the interrupted pull had written

#### Scenario: An edit made meanwhile

- **WHEN** the user edited a file after the interruption and the pull's change doesn't fit under the edit
- **THEN** the file stays as the user has it, the state stays, and oshbx doesn't apply any of the pull

#### Scenario: A path changed its type

- **WHEN** an interrupted pull turned a directory into a file, or the reverse, and the next pull runs
- **THEN** that pull goes on from where the first one stopped

#### Scenario: No tree to go on from

- **WHEN** the interrupted pull didn't save a tree under the ref
- **THEN** oshbx warns and merges onto the working tree as it's now

### Requirement: An unwritable index

When git can't write its index, because a git command of the user or a stale lock holds it,
the changes SHALL remain. oshbx SHALL not record the conflicts yet.
The next pull SHALL record them and go on from where this one stopped.

#### Scenario: A locked index

- **WHEN** a stale lock or a git command of the user has the index of the host while a pull applies its changes
- **THEN** oshbx says the conflicts aren't recorded yet, the state stays, and the next pull records them

#### Scenario: The next pull goes on

- **WHEN** the next pull runs after that
- **THEN** it records the conflicts and brings the rest

#### Scenario: oshbx names the files it added

- **WHEN** such a pull added files
- **THEN** oshbx names them, and the next pull goes on without stopping on them

### Requirement: The state file before the merge

When oshbx can't write the state file before it applies anything, it SHALL pull nothing.
The next pull offers the work again, and the state remains as before.

#### Scenario: Unwritable

- **WHEN** oshbx can't write the state file at the start of a pull
- **THEN** oshbx pulls nothing, the state stays, and it says the work is still in the sandbox

### Requirement: The state file after the merge

When oshbx can't write the state file after it applies the changes, the changes SHALL stay.
The old state remains and offers them again at the next pull, and oshbx says so.

#### Scenario: Unwritable at the end

- **WHEN** oshbx can't write the state file at the end of a pull
- **THEN** the changes remain, and the next pull offers them again

### Requirement: oshbx puts back a write that stopped

When `git apply` stops on an error or a signal kills it midway,
oshbx SHALL put the files back as they were. oshbx also keeps the state.
That way the next pull offers the work again.

#### Scenario: An error

- **WHEN** `git apply` stops on an error
- **THEN** the files are back as they were and the state stays.
  The next pull applies them

#### Scenario: Killed midway

- **WHEN** a signal kills `git apply` after it wrote some of the files
- **THEN** the files are back as they were, and the next pull applies them

### Requirement: Copies that oshbx can't put back

When oshbx can't put a file back after a stopped write, its copy from before the pull SHALL stay in the scratch folder.
The scratch folder is kept too. oshbx SHALL name the files and the folder.

#### Scenario: Not put back

- **WHEN** oshbx can't put a file back after `git apply` stopped
- **THEN** oshbx names it, says where its copy is, and the scratch folder isn't removed

### Requirement: What oshbx puts back

A path the apply never reached SHALL not change. oshbx SHALL put a link back by what it points to. oshbx SHALL put a
directory that was to become a file back as before.
The copy of the file in it SHALL complete a directory put back in part.

#### Scenario: A file the apply stopped before

- **WHEN** the apply stopped before it reached a file
- **THEN** the file isn't touched, and oshbx says nothing of it

#### Scenario: A link set to point elsewhere

- **WHEN** the apply had made a link point elsewhere before it stopped
- **THEN** the link points where it did before the pull

#### Scenario: A directory that was to become a file

- **WHEN** the apply had turned a directory into a file before it stopped
- **THEN** the directory is back as the host had it

#### Scenario: A directory put back in part

- **WHEN** a copy brings back the directory of a file but not the file itself
- **THEN** the copy of the file completes it

#### Scenario: A file of a directory with no copy

- **WHEN** no copy can put back a file of a directory
- **THEN** oshbx names that file, and the copies that exist stay in the scratch folder

### Requirement: Signals while oshbx writes the files

From the moment it puts the files back until the write ends, oshbx SHALL ignore INT, TERM and HUP.
That way a signal can't cut the write short.
Then it SHALL handle them as it found them.

#### Scenario: Handled as found

- **WHEN** a pull ends
- **THEN** oshbx handles INT, TERM and HUP as it did before the pull

### Requirement: A pull at a session's exit

A pull that a signal stopped at the exit of a session SHALL NOT resurrect, at the next pull,
what an earlier pull deleted.

#### Scenario: Deleted by an earlier pull

- **WHEN** an earlier pull deleted a file, and another pull follows a stopped pull at the session's exit
- **THEN** the file doesn't come back

### Requirement: oshbx checks what comes from the sandbox

oshbx SHALL apply nothing when what the sandbox hands to a pull isn't as expected.
The message SHALL name the step that failed.

#### Scenario: A link in the sync directory

- **WHEN** the sandbox left a link in `.oshbx-sync-out`
- **THEN** oshbx refuses to read through it or to apply anything, and names the step

#### Scenario: An empty head

- **WHEN** the head of the sync output is empty
- **THEN** oshbx doesn't apply anything and keeps the state

#### Scenario: A path under .git

- **WHEN** the tree of the sandbox contains a path under `.git`
- **THEN** oshbx refuses it and doesn't write anything

#### Scenario: A head without a tree id

- **WHEN** the head of the sync output isn't two ids
- **THEN** oshbx refuses it and doesn't write anything

#### Scenario: A pack that is no pack

- **WHEN** the pack of the sync output isn't a pack
- **THEN** oshbx refuses it and doesn't write anything

#### Scenario: A base tree that is no tree id

- **WHEN** the state file's base tree isn't a tree id
- **THEN** oshbx pulls nothing, and names `oshbx discard` as the way to keep what the sandbox contains

#### Scenario: The tree of the last sync no longer exists

- **WHEN** the sandbox no longer contains the tree of the last sync, or its checkout is unreadable
- **THEN** oshbx merges nothing onto the working tree of the host, and the message gives the step and `oshbx discard`

### Requirement: Never through a link

A pull SHALL NOT write through a link.
When a path to write has a link among its parent directories, oshbx SHALL NOT apply anything.
The message SHALL name the link and the way out.

#### Scenario: A link in the parent directories of a path

- **WHEN** the host keeps a directory as a link and the sandbox changed a file under it
- **THEN** oshbx doesn't apply anything and names the link, and the file beyond the link is safe

#### Scenario: A directory that became a link

- **WHEN** the sandbox replaced a directory with a link
- **THEN** the link arrives as a link, and oshbx doesn't write anything beyond it

### Requirement: oshbx doesn't write what it can't keep

When oshbx can't keep an uncommitted file inside a directory the sandbox made a file,
it SHALL name both paths and not apply anything.
A modified file where the sandbox made a directory gets the same treatment.

#### Scenario: A file inside a directory that became a file

- **WHEN** the host has an uncommitted file inside a directory that the sandbox replaced with a file
- **THEN** oshbx names the file and the directory, and doesn't apply anything

#### Scenario: A file in a directory the sandbox made

- **WHEN** the host modified a file that the sandbox replaced with a directory
- **THEN** oshbx names both, and doesn't apply anything

### Requirement: No write without a copy first

Before it writes the merge, oshbx copies each file that the merge changes.
When a copy fails because the disk is full, oshbx SHALL NOT apply anything and the state SHALL stay.

#### Scenario: No space left

- **WHEN** oshbx can't copy a file before it writes the merge
- **THEN** oshbx doesn't apply anything, the state stays, and the next pull offers the work again

### Requirement: A sandbox that doesn't start

When the sandbox doesn't start, a pull SHALL NOT apply anything, and the message SHALL name the step.

#### Scenario: It doesn't start

- **WHEN** the sandbox doesn't start as a pull begins
- **THEN** oshbx pulls nothing and the message gives the step
