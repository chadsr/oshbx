# Spec Delta

## MODIFIED Requirements

### Requirement: A persisted directory is saved on the machine

A `persist DIR` line of a conf SHALL declare a directory of the sandbox whose content oshbx keeps past the sandbox.
DIR SHALL be below `/sandbox` and never `/sandbox` itself. oshbx SHALL save it
as one archive under the directory of the state file, at `<sandbox>.state<DIR>.tzst`.
It SHALL put a saved archive into a sandbox it creates before its first session starts.

#### Scenario: The sessions and the history

- **WHEN** a harness persists `/sandbox/.local/share/opencode` and `/sandbox/.local/state/opencode`
- **THEN** oshbx saves both under `<sandbox>.state/`,
  at `sandbox/.local/share/opencode.tzst` and `sandbox/.local/state/opencode.tzst`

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

#### Scenario: An archive of the former name

- **WHEN** the directory of the state file contains `<DIR>.tgz` and no `<DIR>.tzst`
- **THEN** oshbx reads nothing from it, and a sandbox it creates starts without the directory

### Requirement: Saved state is data

oshbx SHALL save each directory as one archive of its tree, with its links, its modes and its FIFOs.
It SHALL leave out a socket and say how many it left out.
The sandbox SHALL pack the archive with `tar` and `zstd`.
Before the host gets the archive, the sandbox SHALL list it to its end and count its members.
The count SHALL be what the directory contains without its sockets.
The host SHALL NOT read an archive.
It SHALL take the archive only when it received as many bytes as the sandbox says it packed.
It SHALL rename it into place then, so that an archive is whole or absent.
The archive SHALL be `0600`, whatever the sandbox had.
When it saves one, oshbx SHALL name the directory and the size of the archive. oshbx SHALL save nothing from a sandbox
that lacks `tar` or `zstd`.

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

#### Scenario: A stream that doesn't arrive whole

- **WHEN** the host receives fewer bytes of a save than the sandbox says it packed
- **THEN** the save fails as a save of that kind fails, and the last whole archive is still there

#### Scenario: An archive that lists fewer members than the directory contains

- **WHEN** the sandbox lists fewer members in the archive it packed than the directory contains without its sockets
- **THEN** the sandbox doesn't send the archive.
  The save fails as a save of that kind fails, and the last whole archive is still there

### Requirement: A failed restore removes the sandbox

When oshbx can't put an archive into a new sandbox, it SHALL delete the sandbox and stop with the error.
Before it extracts an archive, the sandbox SHALL list it to its end and count its members.
A damaged archive fails there.
The same happens when the sandbox has fewer entries than the archive lists.
For a persisted directory the archive remains.
The error gives the archive's path and says that removing it starts without it.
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

- **WHEN** the archive of a cache is damaged, so that its listing fails, or its upload fails
- **THEN** oshbx deletes the archive, warns, and the session starts without the cache

### Requirement: A cache

A `cache DIR` line of a conf SHALL declare a directory of the sandbox whose content oshbx keeps while it can.
A sandbox gets the directory back only when its platform is the one the cache was saved on.
DIR SHALL follow the rule of a persisted directory,
and no directory SHALL be both. oshbx SHALL save it at `<sandbox>.state<DIR>.<platform>.tzst`,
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
