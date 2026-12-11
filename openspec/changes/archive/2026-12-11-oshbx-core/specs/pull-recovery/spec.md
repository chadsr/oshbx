# pull-recovery Specification (Delta)

## Purpose

A pull that did not finish: one cut short by a signal, one whose write stopped, one whose state could not be recorded, and a sandbox that is gone. The work of the host is never lost and the work of the sandbox is offered again.

## ADDED Requirements

### Requirement: An interrupted pull is finished by the next one

A pull cut short by a signal or a power loss SHALL be gone on with by the next pull. That pull SHALL start from the tree the earlier one started from, the one kept under `refs/oshbx-sync/<sandbox>.host`, never from text the earlier one wrote.

#### Scenario: Something is missing

- **WHEN** a pull was interrupted after it wrote some files, and the user runs `oshbx pull` again
- **THEN** the pull goes on from where the first one stopped and brings what is missing

#### Scenario: The agent went on

- **WHEN** the sandbox changed again after the interruption
- **THEN** the next pull fits what came later onto what the interrupted pull had written

#### Scenario: An edit made in between

- **WHEN** the user edited a file after the interruption and the pull's change does not fit under the edit
- **THEN** the file stays as the user has it, the state stays, and nothing of the pull is applied

#### Scenario: A path changed its type

- **WHEN** an interrupted pull turned a directory into a file, or the reverse, and the next pull runs
- **THEN** that pull goes on from where the first one stopped

#### Scenario: No tree to go on from

- **WHEN** the interrupted pull left no tree under the ref
- **THEN** oshbx warns and merges onto the working tree as it is now

### Requirement: The index could not be written

When git cannot write its index, because a git command of the user or a stale lock holds it, the changes SHALL stay applied and the conflicts SHALL not be recorded yet. The next pull SHALL record them and go on from where this one stopped.

#### Scenario: A locked index

- **WHEN** the index of the host is locked while a pull applies its changes
- **THEN** oshbx says the conflicts are not recorded yet, the state is kept, and the next pull records them

#### Scenario: The next pull goes on

- **WHEN** the next pull runs after that
- **THEN** it records the conflicts and brings the rest

#### Scenario: What it added is named

- **WHEN** such a pull added files
- **THEN** oshbx names them, and the next pull goes on without stopping on them

### Requirement: The state file before the merge

When the state file cannot be written before anything is applied, nothing SHALL be pulled. The state stays as it was and the work is offered again.

#### Scenario: Unwritable

- **WHEN** the state file cannot be written at the start of a pull
- **THEN** nothing is pulled, the state is kept, and oshbx says the work is still in the sandbox

### Requirement: The state file after the merge

When the state file cannot be written after the changes are applied, the changes SHALL stay. The old state remains and offers them again at the next pull, and oshbx says so.

#### Scenario: Unwritable at the end

- **WHEN** the state file cannot be written at the end of a pull
- **THEN** the changes stay applied, and the next pull offers them again

### Requirement: A write that stopped is put back

When `git apply` stops on an error or is killed midway, oshbx SHALL put the files back as they were and keep the state, so that the pull is offered again.

#### Scenario: An error

- **WHEN** `git apply` stops on an error
- **THEN** the files are back as they were, the state is kept, and the next pull applies them

#### Scenario: Killed midway

- **WHEN** `git apply` is killed after it wrote some of the files
- **THEN** the files are back as they were, and the next pull applies them

### Requirement: Copies that cannot be put back

When a file cannot be put back after a stopped write, its copy from before the pull SHALL stay in the scratch folder, which is kept, and oshbx SHALL name the files and the folder.

#### Scenario: Not put back

- **WHEN** a file cannot be put back after `git apply` stopped
- **THEN** oshbx names it, says where its copy is, and the scratch folder is not removed

### Requirement: What is put back, exactly

A path the apply never reached SHALL NOT be touched. A link SHALL be put back by what it points to. A directory that was to become a file SHALL be put back as it was, and a directory put back in part SHALL be completed by the copy of the file in it.

#### Scenario: A file the apply never reached

- **WHEN** the apply stopped before it reached a file
- **THEN** the file is not touched, and oshbx says nothing of it

#### Scenario: A link set to point elsewhere

- **WHEN** the apply had made a link point elsewhere before it stopped
- **THEN** the link points where it did before the pull

#### Scenario: A directory that was to become a file

- **WHEN** the apply had turned a directory into a file before it stopped
- **THEN** the directory is back as it was

#### Scenario: A directory put back in part

- **WHEN** a copy brings back the directory of a file but not the file itself
- **THEN** the copy of the file completes it

#### Scenario: A file of a directory with no copy

- **WHEN** no copy can put back a file of a directory
- **THEN** that file is named, and the copies that exist stay in the scratch folder

### Requirement: Signals while the files are written

From the moment the files are put back until the write is done, oshbx SHALL ignore INT, TERM and HUP, so that a signal cannot cut the write short. Then it SHALL handle them as it found them.

#### Scenario: Handled as found

- **WHEN** a pull ends
- **THEN** INT, TERM and HUP are handled as they were before the pull

### Requirement: A pull at a session's exit

A pull that was stopped at the exit of a session SHALL NOT resurrect, at the next pull, what an earlier pull deleted.

#### Scenario: Deleted by an earlier pull

- **WHEN** an earlier pull deleted a file, and a stopped pull at the session's exit is followed by another
- **THEN** the file stays deleted

### Requirement: What comes from the sandbox is checked

oshbx SHALL apply nothing when what the sandbox hands to a pull is not as expected. The message SHALL name the step that failed.

#### Scenario: A link in the sync directory

- **WHEN** the sandbox left a link in `.oshbx-sync-out`
- **THEN** oshbx reads nothing through it, applies nothing, and names the step

#### Scenario: An empty head

- **WHEN** the head of the sync output is empty
- **THEN** oshbx applies nothing and keeps the state

#### Scenario: A path under .git

- **WHEN** the tree of the sandbox holds a path under `.git`
- **THEN** oshbx refuses it and writes nothing

#### Scenario: A head that names no tree

- **WHEN** the head of the sync output is not two ids
- **THEN** oshbx refuses it and writes nothing

#### Scenario: A pack that is no pack

- **WHEN** the pack of the sync output is not a pack
- **THEN** oshbx refuses it and writes nothing

#### Scenario: A base tree that is no tree id

- **WHEN** the state file's base tree is not a tree id
- **THEN** oshbx pulls nothing, and names `oshbx discard` as the way to keep what the sandbox holds

#### Scenario: The tree of the last sync is gone

- **WHEN** the sandbox no longer holds the tree of the last sync, or its checkout cannot be read
- **THEN** nothing is merged onto the working tree of the host, and the message names the step and `oshbx discard`

### Requirement: Never through a link

A pull SHALL NOT write through a link. When a path to be written has a link among the directories above it, nothing SHALL be applied, and the message SHALL name the link and the way out.

#### Scenario: A link above a path

- **WHEN** the host keeps a directory as a link and the sandbox changed a file under it
- **THEN** nothing is applied, oshbx names the link, and the file beyond the link is safe

#### Scenario: A directory that became a link

- **WHEN** the sandbox replaced a directory with a link
- **THEN** the link arrives as a link, and nothing is written beyond it

### Requirement: Nothing is written when it cannot be kept

When oshbx cannot keep an uncommitted file inside a directory the sandbox made a file, or a modified file where the sandbox made a directory, it SHALL name both paths and apply nothing.

#### Scenario: A file inside a directory that became a file

- **WHEN** the host has an uncommitted file inside a directory that the sandbox replaced with a file
- **THEN** oshbx names the file and the directory, and applies nothing

#### Scenario: A file where the sandbox made a directory

- **WHEN** the host modified a file that the sandbox replaced with a directory
- **THEN** oshbx names both, and applies nothing

### Requirement: Nothing is copied aside, nothing is written

Before the merge is written, oshbx copies each file it will touch. When a copy cannot be made, for want of space, nothing SHALL be applied and the state SHALL stay.

#### Scenario: No space left

- **WHEN** a file cannot be copied aside before the merge is written
- **THEN** nothing is applied, the state stays, and the pull is offered again

### Requirement: A sandbox that does not start

When the sandbox does not start, a pull SHALL apply nothing and name the step.

#### Scenario: It does not start

- **WHEN** the sandbox does not start as a pull begins
- **THEN** nothing is pulled and the message names the step
