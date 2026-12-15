# pull-conflicts Specification (Delta)

## Purpose

The edits a pull refuses to decide: the work of the host that the sandbox would undo, the lines both sides changed,
and the files that decide what oshbx carries.
How they are recorded, and how oshbx waits for the user.

## ADDED Requirements

### Requirement: A clash in a file

When the host and the sandbox changed the same lines of a file, the file SHALL get conflict markers,
and the conflict SHALL be recorded in the index as a merge leaves it.
The pull counts as done.

#### Scenario: Both edited the same lines

- **WHEN** the host and the agent edited the same lines of a file
- **THEN** the file holds conflict markers, `git status` lists it as unmerged, and the pull counts as done

### Requirement: Uncommitted work is never undone

When the sandbox set a file back to its committed state, or deleted it,
while the copy on the host held work that was not committed at the push,
the host's version SHALL be kept and the file listed as `CONFLICT (undone)`.
The rest arrives.

#### Scenario: Deleted there, edited here

- **WHEN** the agent deleted a file the host had edited without committing it at the push
- **THEN** the host keeps its file, the pull lists it as `CONFLICT (undone)`, and the other changes arrive

#### Scenario: Set back to the committed state

- **WHEN** the agent set a file back to its committed state while the host still held an uncommitted edit of it
- **THEN** the edit of the host is kept and the file is listed as a conflict

#### Scenario: A file the host had untracked

- **WHEN** the host removed a file from the index alone, with `git rm --cached`,
  before the push and the agent deleted it
- **THEN** the file stays as the host has it, as a conflict

#### Scenario: A clean deletion goes through

- **WHEN** the agent deleted a file that held no uncommitted work of the host
- **THEN** the file is deleted on the host

### Requirement: Modes are kept too

An uncommitted change of mode the sandbox undid SHALL be kept as the host had it, listed as a conflict,
while a change of mode the agent made itself is applied.

#### Scenario: Modes

- **WHEN** the host changed a file's mode without committing it and the sandbox set it back
- **THEN** the host keeps its mode as a conflict, and a change of mode the agent made to another file arrives

### Requirement: Files that decide what oshbx carries

A `.gitignore` or `.gitattributes` the sandbox changed SHALL NOT be applied silently.
The version of the host stays, the version of the sandbox is in stage 3,
and the file is listed as `CONFLICT (kept yours)`.

#### Scenario: A changed gitignore

- **WHEN** the agent edited `.gitignore`
- **THEN** the `.gitignore` of the host stays, the version of the agent is in stage 3,
  and the file is listed as a conflict

### Requirement: Conflicts are recorded

The conflicts of a pull SHALL be recorded in `<sandbox>.conflicts`,
or `<sandbox>.<plugin>-<id>.conflicts` for an extra checkout, for as long as they are unresolved.

#### Scenario: After a pull with conflicts

- **WHEN** a pull ends with conflicts
- **THEN** the conflicts file names them

### Requirement: Unresolved conflicts block

While conflicts of the last pull are unresolved, oshbx SHALL refuse to pull, to push and to start a session.
The message SHALL list the conflicts and the commands to resolve them.

#### Scenario: A push waits

- **WHEN** `oshbx push` runs while a conflict of the last pull is unresolved
- **THEN** the push refuses and names the conflict

#### Scenario: Keeping the file goes in

- **WHEN** the user resolved the conflict and runs `oshbx push`
- **THEN** the push runs

### Requirement: Resolution is detected

A conflict recorded in the index SHALL count as resolved once its path is no longer unmerged.
One that could not be recorded SHALL count as resolved once the file no longer holds the content oshbx wrote,
unless the version of the host is kept: that file is no conflict that is pending, since nothing is left to the user.

#### Scenario: Keep yours

- **WHEN** the user runs `git checkout --ours -- <file> && git reset -q -- <file>` on a conflicted file
- **THEN** the conflict counts as resolved

#### Scenario: A kept file

- **WHEN** a conflicted file whose version of the host is kept could not be recorded in the index
- **THEN** the file is no conflict that is pending: the next pull runs without an edit of it

### Requirement: The index is left alone when it must be

When git holds a merge of the user's own, or a conflicted file has a staged version that exists nowhere else,
the conflict SHALL go into the file only.
The index is not touched, and the message says `not in the index`.
A file inside a submodule, or inside a repository left in the checkout, at any depth, is in no index of the host:
its conflict SHALL go into the file only, and the entry of the submodule SHALL stay in the index.

#### Scenario: A staged version of its own

- **WHEN** a file that conflicts had a staged version of its own
- **THEN** the index is left as it is, the file holds the conflict, and the message says `not in the index`

#### Scenario: A file inside a submodule

- **WHEN** a pull ends in a conflict on a file under a submodule, which no index of the host holds
- **THEN** no index is touched, the file holds both sides, and the conflict is resolved once the file is edited

#### Scenario: A submodule below the top level

- **WHEN** a pull ends in a conflict on a file under a submodule that is not at the top level
- **THEN** no index is touched, the entry of the submodule stays in the index of the host, the file holds both sides,
  and the conflict is resolved once the file is edited

### Requirement: How to resolve a conflict

With each conflict oshbx SHALL print the commands to keep the version of the host or take the version of the sandbox,
for one file or for all of them, and name the refs that hold each version.

#### Scenario: The hints

- **WHEN** a pull ends in conflicts
- **THEN** the output names `git checkout --ours`, `git checkout --theirs`,
  and the refs `refs/oshbx-sync/<sandbox>.host` and `refs/oshbx-sync/<sandbox>.sandbox`
