# sandbox-volumes Specification

## Purpose

The sandbox that replaces one mounts again the volumes an agent or plugin persists,
and the existing volumes a plugin mounts, such as one the host shares with the sandbox.

## Requirements

### Requirement: A persisted volume

`oshbx_persist DIR SUFFIX` SHALL mount the volume `<sandbox>-SUFFIX` read-write at DIR.
Its content stays when oshbx replaces the sandbox.

#### Scenario: The sessions and the history

- **WHEN** an agent persists `data` at `/sandbox/.local/share/opencode` and `state` at `/sandbox/.local/state/opencode`
- **THEN** the sandbox mounts `<sandbox>-data` and `<sandbox>-state` there, read-write

### Requirement: An existing volume keeps its owner

A mounted volume keeps the owner it has: whoever made it gave it that. oshbx SHALL NOT change an existing volume.

#### Scenario: The volume exists

- **WHEN** the volume `<sandbox>-data` exists
- **THEN** oshbx neither creates it again nor changes its owner

### Requirement: Creation of a missing volume

oshbx SHALL create a volume it mounts and that doesn't exist with the labels OpenShell's resource admission looks for,
`openshell.ai/sandbox-attachable=true` and `openshell.ai/sandbox-attachable-workspace=default`.

#### Scenario: A plugin mounts a volume

- **WHEN** a plugin mounts the volume `shared-tools` and no such volume exists
- **THEN** oshbx creates it with both labels and mounts it

### Requirement: The owner of a new persisted volume

The user of the final image SHALL own a persisted volume that oshbx creates, so that the agent can write in it.

#### Scenario: User 1000

- **WHEN** the final image's user is 1000 and oshbx creates `<sandbox>-data`
- **THEN** a container changes the owner of the volume to 1000:1000.
  That container has no network access, a readonly root and no capability except the one to change owners

### Requirement: A mounted volume

`oshbx_mount VOLUME DIR [ro]` SHALL mount the existing volume that VOLUME names at DIR,
without write access when the third argument is `ro`.

#### Scenario: Without write access

- **WHEN** a plugin declares `oshbx_mount shared-tools /mnt/tools ro`
- **THEN** oshbx mounts `shared-tools` at `/mnt/tools` without write access in the sandbox

### Requirement: Mounts go through the driver's configuration

The volumes SHALL reach OpenShell when oshbx creates the sandbox, as the driver's own configuration.
This needs `allow_driver_config = true` in the gateway's configuration, which the README SHALL tell the user to set.

#### Scenario: The created sandbox

- **WHEN** oshbx creates a sandbox
- **THEN** the call includes every declared volume with its directory and its flag for write access

#### Scenario: The README

- **WHEN** a user reads the README
- **THEN** `allow_driver_config = true` appears in it

### Requirement: A changed set of volumes replaces the sandbox

The volumes and their flags SHALL be part of the layout marker,
so that a changed declaration replaces the sandbox at its next start.

#### Scenario: A plugin turned on

- **WHEN** the user turns on a plugin that mounts a volume
- **THEN** oshbx replaces the sandbox at its next start, after its pull

### Requirement: The volumes of the synced directories

The volumes `<sandbox>-checkout` and `<sandbox>-checkout.<plugin>.<id>`, read-write,
SHALL contain the checkout of the project and every extra checkout.
A sandbox oshbx creates SHALL NOT inherit the checkout of a former one,
so oshbx removes a volume of a synced directory that exists and makes it anew.
Besides those and the volumes `oshbx prune --volumes` removes, oshbx SHALL leave every volume alone.

#### Scenario: A new sandbox

- **WHEN** oshbx creates a sandbox and a volume of a synced directory remains from a former sandbox
- **THEN** oshbx removes that volume and makes it anew, empty, and a volume an agent persists remains

#### Scenario: The container of the former sandbox

- **WHEN** oshbx replaces a sandbox and the volume of its checkout is still in use for a moment
- **THEN** oshbx waits until it has removed the volume and made it anew.
  Then it creates the sandbox

### Requirement: Waiting for a volume to come free

The container of a deleted sandbox may go a moment after the sandbox did,
so oshbx SHALL try for up to 30 seconds before it stops.

#### Scenario: The container of the pruned sandbox

- **WHEN** `oshbx prune` deletes a sandbox and the volume of its checkout is still in use for a moment
- **THEN** oshbx waits until OpenShell has removed the volume

### Requirement: The volumes oshbx prune removes

`oshbx prune` SHALL remove the volumes of the checkouts of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
The other volumes it made SHALL stay, and oshbx SHALL name them.
`oshbx prune --volumes` SHALL remove every volume oshbx made, those of the agents and plugins included,
whose sandbox is no longer listed.
The volumes of the sandboxes that stay, and the volumes a plugin mounts, SHALL stay.

#### Scenario: Without the volumes flag

- **WHEN** `oshbx prune` deletes a sandbox
- **THEN** oshbx removes the volumes of its checkouts, and the volumes of its agents stay, and oshbx names them

#### Scenario: With the volumes flag

- **WHEN** `oshbx prune --volumes` runs
- **THEN** oshbx removes the volumes of the deleted sandboxes and of those that no longer exist,
  and oshbx leaves the volumes of the sandboxes that remain and the volumes a plugin mounts as they are
