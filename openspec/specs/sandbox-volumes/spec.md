# sandbox-volumes Specification

## Purpose

What outlives a sandbox: the volumes an agent or plugin persists, which a replacement sandbox mounts again,
and the existing volumes a plugin mounts, such as one the host shares with the sandbox.

## Requirements

### Requirement: A persisted volume

`oshbx_persist DIR SUFFIX` SHALL mount the volume `<sandbox>-SUFFIX` read-write at DIR.
What is in it outlives the sandbox.

#### Scenario: The sessions and the history

- **WHEN** an agent persists `data` at `/sandbox/.local/share/opencode` and `state` at `/sandbox/.local/state/opencode`
- **THEN** the sandbox mounts `<sandbox>-data` and `<sandbox>-state` there, read-write

### Requirement: An existing volume keeps its owner

A mounted volume keeps the owner it has: whoever made it gave it that. oshbx SHALL NOT change an existing volume.

#### Scenario: The volume exists

- **WHEN** the volume `<sandbox>-data` exists
- **THEN** oshbx neither creates it again nor changes its owner

### Requirement: A missing volume is created

A volume oshbx mounts and that does not exist SHALL be created with the labels OpenShell's resource admission looks for,
`openshell.ai/sandbox-attachable=true` and `openshell.ai/sandbox-attachable-workspace=default`.

#### Scenario: A plugin mounts a volume

- **WHEN** a plugin mounts the volume `shared-tools` and no such volume exists
- **THEN** oshbx creates it with both labels and mounts it

### Requirement: The owner of a new persisted volume

A persisted volume that oshbx creates SHALL be made the property of the user of the final image,
so that the agent can write in it.

#### Scenario: User 1000

- **WHEN** the final image's user is 1000 and oshbx creates `<sandbox>-data`
- **THEN** the volume is changed to 1000:1000, by a container with no network,
  a read-only root and only the capability to change owners

### Requirement: A mounted volume

`oshbx_mount VOLUME DIR [ro]` SHALL mount the existing volume VOLUME at DIR, read-only when the third argument is `ro`.

#### Scenario: Read-only

- **WHEN** a plugin declares `oshbx_mount shared-tools /mnt/tools ro`
- **THEN** `/mnt/tools` is mounted read-only from `shared-tools` in the sandbox

### Requirement: Mounts go through the driver's configuration

The volumes SHALL reach OpenShell when the sandbox is created, as the driver's own configuration.
This needs `allow_driver_config = true` in the gateway's configuration, which the README SHALL name as a requirement.

#### Scenario: The created sandbox

- **WHEN** a sandbox is created
- **THEN** the call carries every declared volume with its directory and its read-only flag

#### Scenario: The README

- **WHEN** the requirements in the README are read
- **THEN** `allow_driver_config = true` is named

### Requirement: A changed set of volumes replaces the sandbox

The volumes and their flags SHALL be part of the layout marker,
so that a changed declaration replaces the sandbox at its next start.

#### Scenario: A plugin turned on

- **WHEN** a plugin that mounts a volume is turned on
- **THEN** the sandbox is replaced at its next start, after its pull

### Requirement: The volumes of the synced directories

The checkout of the project and every extra checkout SHALL be mounted from the volumes `<sandbox>-checkout`
and `<sandbox>-checkout.<plugin>.<id>`, read-write.
A sandbox oshbx creates SHALL NOT inherit the checkout of a former one,
so a volume of a synced directory that exists is removed and made anew.
Those, and the volumes `oshbx prune --volumes` removes, SHALL be the only volumes oshbx removes.

#### Scenario: A new sandbox

- **WHEN** a sandbox is created and a volume of a synced directory is left over from a former sandbox
- **THEN** that volume is removed and made anew, empty, and a volume an agent persists is kept

#### Scenario: The container of the former sandbox

- **WHEN** a sandbox is replaced and the volume of its checkout is still in use for a moment
- **THEN** oshbx waits, the volume is removed and made anew, and the sandbox is created

### Requirement: Waiting for a volume to come free

The container of a deleted sandbox may go a moment after the sandbox did,
so oshbx SHALL try for up to 30 seconds before it stops.

#### Scenario: The container of the pruned sandbox

- **WHEN** `oshbx prune` deletes a sandbox and the volume of its checkout is still in use for a moment
- **THEN** oshbx waits until the volume is removed

### Requirement: The volumes oshbx prune removes

`oshbx prune` SHALL remove the volumes of the checkouts of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
The other volumes it made SHALL stay, and oshbx SHALL name them.
`oshbx prune --volumes` SHALL remove every volume oshbx made, those of the agents and plugins included,
whose sandbox is no longer listed.
The volumes of the sandboxes that stay, and the volumes a plugin mounts, SHALL stay.

#### Scenario: Without --volumes

- **WHEN** `oshbx prune` deletes a sandbox
- **THEN** the volumes of its checkouts are removed, and the volumes of its agents stay and are named

#### Scenario: With --volumes

- **WHEN** `oshbx prune --volumes` runs
- **THEN** the volumes of the deleted sandboxes and of those that were gone are removed,
  and the volumes of the sandboxes that stay are kept, and so is a volume a plugin mounts
