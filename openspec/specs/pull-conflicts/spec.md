# pull-conflicts Specification

## Purpose

A pull refuses to decide between the work of the host that the sandbox would undo and the lines both sides changed.
It also refuses to decide between the files that say what oshbx brings back.
The requirements below cover how oshbx records such edits and how it waits for the user.

## Requirements

### Requirement: A clash in a file

When the host and the sandbox changed the same lines of a file, the file SHALL get conflict markers.
The index SHALL record the conflict as a merge leaves it.
The pull counts as done.

#### Scenario: Both edited the same lines

- **WHEN** the host and the agent edited the same lines of a file
- **THEN** the file holds conflict markers, `git status` lists it as unmerged, and the pull counts as done

### Requirement: Uncommitted work is never undone

The copy on the host may have work that wasn't committed at the push.
When the sandbox set that file back to its committed state, or deleted it, oshbx SHALL keep the host's version.
It SHALL list the file as `CONFLICT (undone)`.
The rest arrives.

#### Scenario: Deleted there, edited here

- **WHEN** the agent deleted a file the host had edited without committing it at the push
- **THEN** the host keeps its file and the pull lists it as `CONFLICT (undone)`, and the other changes arrive

#### Scenario: Set back to the committed state

- **WHEN** the agent set a file back to its committed state while the host still had an uncommitted edit of it
- **THEN** the host keeps the edit and the pull lists the file as a conflict

#### Scenario: A file the host had untracked

- **WHEN** the host removed a file from the index alone, with `git rm --cached`, before the push,
  and the agent deleted it
- **THEN** the file stays as the host has it, as a conflict

#### Scenario: A clean deletion goes through

- **WHEN** the agent deleted a file that didn't contain uncommitted work of the host
- **THEN** oshbx deletes the file on the host

### Requirement: Modes count as well

oshbx SHALL keep an uncommitted change of mode the sandbox undid as the host had it and list it as a conflict.
The change of mode the agent made itself goes in.

#### Scenario: Modes

- **WHEN** the host changed a file's mode without committing it and the sandbox set it back
- **THEN** the host keeps its mode as a conflict, and a change of mode the agent made to another file arrives

### Requirement: Files that say what oshbx brings back

oshbx SHALL NOT apply a `.gitignore` or `.gitattributes` the sandbox changed on its own.
The version of the host stays, the version of the sandbox is in stage 3,
and oshbx lists the file as `CONFLICT (kept yours)`.

#### Scenario: A changed gitignore

- **WHEN** the agent edited `.gitignore`
- **THEN** the `.gitignore` of the host stays, the version of the agent is in stage 3,
  and the pull lists the file as a conflict

### Requirement: Recording of conflicts

oshbx SHALL record the conflicts of a pull in `<sandbox>.conflicts`,
or `<sandbox>.<plugin>-<id>.conflicts` for an extra checkout, for as long as they're unresolved.

#### Scenario: After a pull with conflicts

- **WHEN** a pull ends with conflicts
- **THEN** the conflicts file names them

### Requirement: Unresolved conflicts block

While conflicts of the last pull remain open, oshbx SHALL refuse to pull, to push and to start a session.
The message SHALL list the conflicts and the commands to resolve them.

#### Scenario: A push waits

- **WHEN** `oshbx push` runs while a conflict of the last pull remains open
- **THEN** the push refuses and names the conflict

#### Scenario: Keeping the file goes in

- **WHEN** the user resolved the conflict and runs `oshbx push`
- **THEN** the push runs

### Requirement: Detection of a resolution

A conflict recorded in the index SHALL count as resolved once its path is no longer unmerged.
One that git couldn't record SHALL count as resolved once the file no longer contains the content oshbx wrote.
That holds unless the user keeps the version of the host.
Such a file is no conflict that is pending, because the user has nothing left to do.

#### Scenario: Keep yours

- **WHEN** the user runs `git checkout --ours -- <file> && git reset -q -- <file>` on a conflicted file
- **THEN** the conflict counts as resolved

#### Scenario: A kept file

- **WHEN** git couldn't record a conflicted file in the index and the file keeps the version of the host
- **THEN** the file is no conflict that is pending: the next pull runs without an edit of it

### Requirement: An index oshbx leaves alone

When git holds a merge of the user's own, the conflict SHALL go into the file alone.
That holds for a conflicted file with a staged version that exists nowhere else too.
The index isn't touched, and the message says `not in the index`.
A file inside a submodule, or inside a repository left in the checkout, at any depth, is in no index of the host.
Its conflict SHALL go into the file alone.
The entry of the submodule SHALL stay in the index.

#### Scenario: A staged version of its own

- **WHEN** a file that conflicts had a staged version of its own
- **THEN** oshbx leaves the index as it's and the file contains the conflict.
  The message says `not in the index`

#### Scenario: A file inside a submodule

- **WHEN** a pull ends in a conflict on a file under a submodule, which no index of the host holds
- **THEN** the index of the host doesn't change and the file contains both sides.
  The conflict counts as resolved once the user edits the file

#### Scenario: A submodule below the top level

- **WHEN** a pull ends in a conflict on a file under a submodule that is not at the top level
- **THEN** the index of the host doesn't change and the entry of the submodule stays in it.
  The file contains both sides, and the conflict counts as resolved once the user edits the file

### Requirement: How to resolve a conflict

With each conflict oshbx SHALL print the commands to keep the version of the host or to take the version of the sandbox.
The commands cover one file or every file, and come with the refs of each version.
Each command SHALL name the paths it resolves, quoted for the shell, and SHALL apply to a conflict that remains.

#### Scenario: The hints

- **WHEN** a pull ends in conflicts
- **THEN** the output names `git checkout --ours`, `git checkout --theirs`,
  and the refs `refs/oshbx-sync/<sandbox>.host` and `refs/oshbx-sync/<sandbox>.sandbox`

#### Scenario: A file the sandbox deleted

- **WHEN** a conflict remains on a file the sandbox deleted and the host had edited
- **THEN** the command to take the version of the sandbox is `git rm -- <file>`,
  and no command names `git checkout --theirs`

#### Scenario: A file the host deleted

- **WHEN** a conflict remains on a file the host deleted and the agent edited
- **THEN** the command to keep the version of the host is `git rm -- <file>`,
  and the command to take the version of the sandbox names `git checkout --theirs`
