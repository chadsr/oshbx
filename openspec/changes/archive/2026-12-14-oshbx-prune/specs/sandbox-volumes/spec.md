## MODIFIED Requirements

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

## ADDED Requirements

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
