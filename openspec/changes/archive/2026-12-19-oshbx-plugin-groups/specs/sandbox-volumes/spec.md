# Spec Delta

## MODIFIED Requirements

### Requirement: A persisted volume

`oshbx_persist DIR SUFFIX` SHALL mount the volume `<sandbox>-SUFFIX` read-write at DIR.
Its content stays when oshbx replaces the sandbox.

#### Scenario: The sessions and the history

- **WHEN** a harness persists `data` at `/sandbox/.local/share/opencode` and `state` at `/sandbox/.local/state/opencode`
- **THEN** the sandbox mounts `<sandbox>-data` and `<sandbox>-state` there, read-write

### Requirement: The volumes of the synced directories

The volumes `<sandbox>-checkout` and `<sandbox>-checkout.<plugin>.<id>`, read-write,
SHALL contain the checkout of the project and every extra checkout.
A sandbox oshbx creates SHALL NOT inherit the checkout of a former one,
so oshbx removes a volume of a synced directory that exists and makes it anew.
Besides those and the volumes `oshbx prune --volumes` removes, oshbx SHALL leave every volume alone.

#### Scenario: A new sandbox

- **WHEN** oshbx creates a sandbox and a volume of a synced directory remains from a former sandbox
- **THEN** oshbx removes that volume and makes it anew, empty, and a volume a harness persists remains

#### Scenario: The container of the former sandbox

- **WHEN** oshbx replaces a sandbox and the volume of its checkout is still in use for a moment
- **THEN** oshbx waits until it has removed the volume and made it anew.
  Then it creates the sandbox

### Requirement: The volumes oshbx prune removes

`oshbx prune` SHALL remove the volumes of the checkouts of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
The other volumes it made SHALL stay, and oshbx SHALL name them.
`oshbx prune --volumes` SHALL remove every volume oshbx made, those that plugins persist included,
whose sandbox is no longer listed.
The volumes of the sandboxes that stay, and the volumes a plugin mounts, SHALL stay.

#### Scenario: Without the volumes flag

- **WHEN** `oshbx prune` deletes a sandbox
- **THEN** oshbx removes the volumes of its checkouts, and the volumes its harnesses persist stay, and oshbx names them

#### Scenario: With the volumes flag

- **WHEN** `oshbx prune --volumes` runs
- **THEN** oshbx removes the volumes of the deleted sandboxes and of those that no longer exist,
  and it leaves the volumes of the sandboxes that remain and the volumes a plugin mounts as they are
