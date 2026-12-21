# sandbox-volumes Specification

## Purpose

A sandbox that replaces one mounts again the volumes a plugin mounts, such as one the host shares with the sandbox.
It gets back the directories that the plugins persist from a copy that oshbx saves on the machine.

## Requirements

### Requirement: A persisted directory is saved on the machine

`oshbx_persist DIR` SHALL declare a directory of the sandbox whose content oshbx keeps past the sandbox. oshbx SHALL
save it as plain files under the directory of the state file, in `<sandbox>.state/<DIR>`, and SHALL put a saved copy
into a sandbox it creates before its first session starts.

#### Scenario: The sessions and the history

- **WHEN** a harness persists `/sandbox/.local/share/opencode` and `/sandbox/.local/state/opencode`
- **THEN** oshbx saves both under `<sandbox>.state/`, each at its path of the sandbox

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the new sandbox contains what the copies contain, before its first session starts

#### Scenario: A plugin that persists

- **WHEN** a plugin declares `oshbx_persist`
- **THEN** the directory is a plain directory of the sandbox, and the session goes on

#### Scenario: Without a driver plugin

- **WHEN** oshbx runs with `from=` or `template=` and a harness persists a directory
- **THEN** oshbx saves the directory, and a replacement sandbox gets it back

### Requirement: A pull saves the state

At the end of each pull that started the sandbox, oshbx SHALL save each directory the plugins persist,
whatever came of the tree.
The pull before a push SHALL NOT save, and a pull while another session uses the sandbox SHALL NOT either.

#### Scenario: The end of the last session

- **WHEN** the last session of a sandbox ends
- **THEN** oshbx saves each persisted directory after its pull

#### Scenario: Another session still runs

- **WHEN** a session ends and another session uses the sandbox
- **THEN** oshbx doesn't save

#### Scenario: The pull before a push

- **WHEN** `oshbx push` pulls before it pushes
- **THEN** that pull doesn't save

#### Scenario: The pull before a replacement

- **WHEN** oshbx pulls a sandbox that it's about to replace
- **THEN** oshbx saves each persisted directory before it deletes the sandbox

#### Scenario: A pull by hand

- **WHEN** `oshbx pull` runs
- **THEN** oshbx saves each persisted directory

#### Scenario: The pull of the tree fails

- **WHEN** the pull of the tree fails after the sandbox started
- **THEN** oshbx saves each persisted directory all the same, and reports the failure

### Requirement: Saved state is data

oshbx SHALL save plain files and directories alone.
It SHALL drop a link and say how many it dropped, and drop a socket, a FIFO or a device without a word.
It SHALL make every file `0600` and every directory `0700`, whatever the sandbox had.
It SHALL write a copy beside the last one and rename it into place, so that a copy is whole or absent.

#### Scenario: A link in the state

- **WHEN** a persisted directory contains two links
- **THEN** the copy doesn't contain them, and oshbx says it dropped two

#### Scenario: A socket

- **WHEN** a persisted directory contains a socket
- **THEN** the copy doesn't contain it, and oshbx doesn't mention it

#### Scenario: Modes

- **WHEN** the sandbox contains a file with `0644` and a directory with `0755`
- **THEN** the copy contains the file as `0600` and the directory as `0700`

#### Scenario: An interrupted save

- **WHEN** oshbx is ended while it writes a copy
- **THEN** the last whole copy is still there

### Requirement: A pull never replaces a copy with nothing

When a persisted directory is empty, or when its path has a link or something else than a directory,
oshbx SHALL keep the copy it has.
It SHALL say so, and name `oshbx rebuild <dir>` as the way to put the copy into the sandbox.

#### Scenario: The agent emptied it

- **WHEN** the agent removes a persisted directory, or every file in it
- **THEN** the copy stays as it was, and oshbx names `oshbx rebuild`

#### Scenario: A link in its place

- **WHEN** a persisted directory is a link at the end of a session
- **THEN** the copy stays, and oshbx names `oshbx rebuild`

#### Scenario: A directory never saved

- **WHEN** the agent removes every file of a persisted directory that oshbx has no copy of
- **THEN** oshbx goes on

### Requirement: A failed restore removes the sandbox

When oshbx can't put a copy into a sandbox it created, or the sandbox contains fewer files than the copy,
oshbx SHALL delete that sandbox and stop with the error.
The copy SHALL stay, and the next run SHALL create the sandbox and try again.

#### Scenario: The upload fails

- **WHEN** the upload of a copy into a new sandbox fails
- **THEN** oshbx deletes the sandbox and says what OpenShell said, and the copy is still there

#### Scenario: A copy that doesn't arrive whole

- **WHEN** the new sandbox contains fewer files than the copy after the upload
- **THEN** oshbx deletes the sandbox and stops with an error

#### Scenario: The next run

- **WHEN** oshbx runs again after a failed restore
- **THEN** it creates the sandbox and puts the copy into it

### Requirement: A failed save keeps the last copy

When a save fails, oshbx SHALL say so,
and the last copy SHALL stay. oshbx SHALL NOT delete a sandbox after a save of it failed.

#### Scenario: The end of a session

- **WHEN** a save fails at the end of a session
- **THEN** oshbx prints a warning and goes on

#### Scenario: Before a replacement

- **WHEN** a save fails in the pull before a replacement
- **THEN** oshbx doesn't replace the sandbox and exits with status 1

### Requirement: An existing volume keeps its owner

A mounted volume keeps the owner it has: whoever made it gave it that. oshbx SHALL NOT change an existing volume.

#### Scenario: The volume exists

- **WHEN** the volume `shared-tools` exists
- **THEN** oshbx neither creates it again nor changes its owner

### Requirement: Creation of a missing volume

oshbx SHALL create a volume it mounts and that doesn't exist with the labels OpenShell's resource admission looks for,
`openshell.ai/sandbox-attachable=true` and `openshell.ai/sandbox-attachable-workspace=default`.

#### Scenario: A plugin mounts a volume

- **WHEN** a plugin mounts the volume `shared-tools` and no such volume exists
- **THEN** oshbx creates it with both labels and mounts it

### Requirement: A mounted volume

`oshbx_mount VOLUME DIR [ro]` SHALL mount the existing volume that VOLUME names at DIR,
without write access when the third argument is `ro`.

#### Scenario: Without write access

- **WHEN** a plugin declares `oshbx_mount shared-tools /mnt/tools ro`
- **THEN** oshbx mounts `shared-tools` at `/mnt/tools` without write access in the sandbox

### Requirement: Mounts go through the driver's configuration

The volumes SHALL reach OpenShell when oshbx creates the sandbox,
as the driver's own configuration. oshbx SHALL pass it when a plugin mounts a volume, and then alone.
This needs `allow_driver_config = true` in the gateway's configuration,
which the README SHALL tell the user to set for a plugin that mounts a volume.

#### Scenario: The created sandbox

- **WHEN** oshbx creates a sandbox and a plugin mounts a volume
- **THEN** the call includes every declared volume with its directory and its flag for write access

#### Scenario: No plugin that mounts

- **WHEN** oshbx creates a sandbox and no plugin mounts a volume
- **THEN** the call passes no configuration of the driver

#### Scenario: The README

- **WHEN** a user reads the README
- **THEN** `allow_driver_config = true` appears in it, with the plugins that need it

#### Scenario: The gateway refuses

- **WHEN** a plugin mounts a volume and the gateway refuses the configuration of the driver
- **THEN** oshbx prints what OpenShell said and the two ways out, and exits with status 1:
  allow the configuration of the driver in the gateway, or turn the plugin that mounts off

### Requirement: A changed set of volumes replaces the sandbox

The volumes and their flags SHALL be part of the layout marker,
so that a changed declaration replaces the sandbox at its next start.

#### Scenario: A plugin turned on

- **WHEN** the user turns on a plugin that mounts a volume
- **THEN** oshbx replaces the sandbox at its next start, after its pull
