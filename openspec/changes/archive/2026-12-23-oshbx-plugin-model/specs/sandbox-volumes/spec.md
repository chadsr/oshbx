# Spec Delta

## ADDED Requirements

### Requirement: A cache

A `cache DIR` line of a conf SHALL declare a directory of the sandbox whose content oshbx keeps while it can.
A sandbox gets it back only when its platform is the one the cache was saved on.
DIR SHALL follow the rule of a persisted directory,
and no directory SHALL be both. oshbx SHALL save it at `<sandbox>.state<DIR>.<platform>.tgz`,
with the platform the sandbox reports, as `x86_64-musl`.

#### Scenario: The tools of a repository

- **WHEN** the conf of `mise` holds `cache /sandbox/.local/share/mise/installs` and a session installs tools
- **THEN** a replacement sandbox on the same platform starts with them, and `mise install` has nothing to do

#### Scenario: Another platform

- **WHEN** the cache was saved on `x86_64-musl` and the sandbox reports `aarch64-musl`
- **THEN** oshbx restores nothing, and the tools are installed again

#### Scenario: Both

- **WHEN** a conf persists and caches the same directory
- **THEN** oshbx stops and prints the two lines

### Requirement: A save only when something changed

Before it saves a directory, oshbx SHALL hash the path, size and content of every file in it.
It SHALL also hash the path and target of every link.
It SHALL save only when the hash differs from the one of the last save.

#### Scenario: Nothing changed

- **WHEN** a session ends and nothing in a persisted directory changed since the last save
- **THEN** oshbx streams nothing out of the sandbox and prints nothing about it

### Requirement: The directory a message names

Where a message of this capability gives a command with a directory,
`<dir>` SHALL be the directory of the repository the command runs on.
That is the one that holds the session, or the one given on the command line.

#### Scenario: The directory in a warning

- **WHEN** a save fails at the end of a session of `/home/me/proj`
- **THEN** the warning names `oshbx pull /home/me/proj`

#### Scenario: A file written

- **WHEN** the agent writes a file in the directory
- **THEN** oshbx saves the directory at the end of the last session

#### Scenario: A link recreated

- **WHEN** a link of a persisted directory is removed and made again with the same target
- **THEN** the hash is the one of the last save, and oshbx saves nothing

#### Scenario: A file rewritten with the same size

- **WHEN** a file of a persisted directory is rewritten with other content and the same size
- **THEN** the hash differs from the one of the last save, and oshbx saves the directory

## MODIFIED Requirements

### Requirement: A persisted directory is saved on the machine

A `persist DIR` line of a conf SHALL declare a directory of the sandbox whose content oshbx keeps past the sandbox.
DIR SHALL be below `/sandbox` and never `/sandbox` itself. oshbx SHALL save it
as one archive under the directory of the state file, at `<sandbox>.state<DIR>.tgz`.
It SHALL put a saved archive into a sandbox it creates before its first session starts.

#### Scenario: The sessions and the history

- **WHEN** a harness persists `/sandbox/.local/share/opencode` and `/sandbox/.local/state/opencode`
- **THEN** oshbx saves both under `<sandbox>.state/`,
  at `sandbox/.local/share/opencode.tgz` and `sandbox/.local/state/opencode.tgz`

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the new sandbox contains what the archives contain, before its first session starts

#### Scenario: A plugin that persists

- **WHEN** a conf holds `persist /sandbox/.local/share/opencode`
- **THEN** the directory is a plain directory of the sandbox, and the session goes on

#### Scenario: Without a driver plugin

- **WHEN** oshbx runs with `from=` or `template=` and a harness persists a directory
- **THEN** oshbx saves the directory, and a replacement sandbox gets it back

#### Scenario: A directory that isn't allowed

- **WHEN** a conf holds `persist /mnt/tools` or `persist /sandbox`
- **THEN** oshbx stops before anything runs and prints the line

#### Scenario: A directory persisted twice

- **WHEN** two plugins persist the same directory
- **THEN** oshbx stops and prints the two lines

### Requirement: A pull saves the state

At the end of each pull that started the sandbox, oshbx SHALL save each directory the plugins persist or cache,
whatever came of the tree.
The pull before a push SHALL NOT save, and a pull while another session uses the sandbox SHALL NOT either.

#### Scenario: The end of the last session

- **WHEN** the last session of a sandbox ends
- **THEN** oshbx saves each persisted or cached directory after its pull

#### Scenario: Another session still runs

- **WHEN** a session ends and another session uses the sandbox
- **THEN** oshbx doesn't save

#### Scenario: The pull before a push

- **WHEN** `oshbx push` pulls before it pushes
- **THEN** that pull doesn't save

#### Scenario: The pull before a replacement

- **WHEN** oshbx pulls a sandbox that it's about to replace
- **THEN** oshbx saves each persisted or cached directory before it deletes the sandbox

#### Scenario: A pull by hand

- **WHEN** `oshbx pull` runs
- **THEN** oshbx saves each persisted or cached directory

#### Scenario: The pull of the tree fails

- **WHEN** the pull of the tree fails after the sandbox started
- **THEN** oshbx saves each persisted or cached directory all the same, and reports the failure

### Requirement: Saved state is data

oshbx SHALL save each directory as one archive of its tree, with its links, its modes and its FIFOs.
It SHALL leave out a socket and say how many it left out.
It SHALL write an archive beside the last one and rename it into place, so that an archive is whole or absent.
The archive SHALL be `0600`, whatever the sandbox had.
When it saves one, oshbx SHALL name the directory and the size of the archive.

#### Scenario: A link in the state

- **WHEN** a persisted directory contains two links
- **THEN** a sandbox that gets the directory back has the two links

#### Scenario: A socket

- **WHEN** a persisted directory contains a socket
- **THEN** the archive doesn't contain it, and oshbx says it left one out

#### Scenario: Modes

- **WHEN** the sandbox contains a file with `0755` and a directory with `0755` in a persisted directory,
  and its umask is `077`
- **THEN** a sandbox that gets the directory back has them with those modes

#### Scenario: An interrupted save

- **WHEN** oshbx is ended while it writes an archive
- **THEN** the last whole archive is still there

### Requirement: A pull never replaces a copy with nothing

A persisted or cached directory may be gone or empty, or its path may be a link or something else than a directory.
If oshbx holds an archive of it then, oshbx SHALL keep that archive.
It SHALL say so, and name `oshbx rebuild <dir>` as the way to put the archive into the sandbox.
When it doesn't hold an archive of that directory, it SHALL say nothing.

#### Scenario: The agent emptied it

- **WHEN** the agent removes a persisted directory with an archive in the state of oshbx, or every file in it
- **THEN** the copy stays as it was, and oshbx names `oshbx rebuild`

#### Scenario: A link in its place

- **WHEN** a persisted directory with an archive in the state of oshbx is a link at the end of a session
- **THEN** the copy stays, and oshbx names `oshbx rebuild`

#### Scenario: A directory never saved

- **WHEN** the agent removes every file of a persisted directory without an archive in the state of oshbx
- **THEN** oshbx goes on and says nothing

### Requirement: A failed restore removes the sandbox

When oshbx can't put an archive into a sandbox it created, it SHALL delete that sandbox and stop with the error.
It SHALL do the same when the sandbox contains fewer entries than the archive lists.
For a persisted directory the archive remains.
The error gives the path of the archive and says that removing that file starts without it.
It also gives `oshbx discard --state <dir>`, which drops every saved directory of that sandbox.
The next run tries again.
For a cache, oshbx deletes the archive, warns, and goes on.

#### Scenario: The upload fails

- **WHEN** the upload of an archive into a new sandbox fails
- **THEN** oshbx deletes the sandbox and says what OpenShell said, and the archive is still there

#### Scenario: A copy that doesn't arrive whole

- **WHEN** the new sandbox contains fewer entries than the archive lists after the upload
- **THEN** oshbx deletes the sandbox and stops with an error that gives the path of the archive
  and `oshbx discard --state <dir>`

#### Scenario: The next run

- **WHEN** oshbx runs again after a failed restore
- **THEN** it creates the sandbox and puts the archive into it

#### Scenario: A cache that doesn't arrive

- **WHEN** the archive of a cache is damaged, or its upload fails
- **THEN** oshbx deletes the archive, warns, and the session starts without the cache

### Requirement: A failed save keeps the last copy

When a save of a persisted directory fails, oshbx SHALL say so and name `oshbx pull <dir>` to try again.
It SHALL also name `oshbx discard <dir>` to give up what changed since the last copy,
and `oshbx discard --state <dir>` to drop every saved directory of that sandbox too.
The last copy SHALL stay. oshbx SHALL NOT delete a sandbox after a save of it failed.
When a save of a cache fails, oshbx SHALL warn, leave the last copy, and go on.

#### Scenario: The end of a session

- **WHEN** a save fails at the end of a session
- **THEN** oshbx prints a warning that names `oshbx pull`, `oshbx discard` and `oshbx discard --state`, and goes on

#### Scenario: Before a replacement

- **WHEN** the save of a persisted directory fails in the pull before a replacement
- **THEN** oshbx doesn't replace the sandbox and exits with status 1

#### Scenario: A cache before a replacement

- **WHEN** the save of a cache fails in the pull before a replacement
- **THEN** oshbx warns and replaces the sandbox

### Requirement: A mounted volume

A `mount VOLUME DIR [ro]` line of a conf SHALL mount the existing volume that VOLUME names at DIR,
without write access when the third argument is `ro`.

#### Scenario: Without write access

- **WHEN** a conf holds `mount shared-tools /mnt/tools ro`
- **THEN** oshbx mounts `shared-tools` at `/mnt/tools` without write access in the sandbox

#### Scenario: A target with a backslash

- **WHEN** a conf holds `mount shared-tools /mnt/a\b`
- **THEN** the mount configuration oshbx passes parses as JSON and carries `/mnt/a\b` as it is
