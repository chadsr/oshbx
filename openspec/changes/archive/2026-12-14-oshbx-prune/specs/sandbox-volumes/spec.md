## MODIFIED Requirements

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

## ADDED Requirements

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
