# Spec Delta

## ADDED Requirements

### Requirement: A pull from the directory of a checkout

`oshbx pull` on the host, in a directory that sandboxes sync as an extra checkout,
SHALL pull that checkout from those sandboxes.
They act as they would in any other repository of the user.
It SHALL pull that checkout alone: the project checkout of those sandboxes SHALL NOT be pulled.
A directory with a state file of its own SHALL be pulled from its sandbox too, as for any repository.

#### Scenario: Sandboxes that sync the checkout

- **WHEN** `oshbx pull` runs in a directory on the host that sandboxes sync as an extra checkout,
  with edits of it in more than one of them
- **THEN** the edits of all of them come back, and the project checkout of none of them is pulled

#### Scenario: A directory with a sandbox of its own

- **WHEN** `oshbx pull` runs in a directory that has a sandbox of its own and that another sandbox syncs
  as an extra checkout
- **THEN** oshbx pulls from both

### Requirement: The sandboxes are left as they were found

A pull from the directory of a checkout SHALL leave each sandbox as it found it.
One that runs SHALL NOT be stopped.
One that was stopped, and that the pull starts to read, SHALL be stopped again once the pull is over.

#### Scenario: A sandbox that runs

- **WHEN** `oshbx pull` runs in that directory and a session runs on a sandbox that syncs it
- **THEN** the checkout is pulled from that sandbox alongside the session, and the sandbox isn't stopped

#### Scenario: A sandbox that was stopped

- **WHEN** `oshbx pull` runs in that directory and a sandbox that syncs it was stopped
- **THEN** the pull starts it and pulls the checkout, then stops it again

### Requirement: A pull that fails for one sandbox

A pull that fails for one sandbox SHALL NOT keep oshbx from pulling from the others. oshbx SHALL exit with a status
other than 0.
The messages of that pull SHALL give the project of the sandbox, where its `oshbx discard` runs.

#### Scenario: One of two fails

- **WHEN** `oshbx pull` runs in that directory and the pull fails for one of the sandboxes that sync it
- **THEN** oshbx pulls from the other and exits with a status other than 0,
  and its message gives the project of the sandbox that failed

### Requirement: The other commands in that directory

`oshbx push`, `stop`, `rebuild` and `discard` run in the directory of an extra checkout SHALL act on a sandbox of the
directory's own alone.
They act as they would in any other repository of the user.

#### Scenario: Stop in the directory of a checkout

- **WHEN** `oshbx stop` runs in a directory that sandboxes sync as an extra checkout and that has no sandbox of its own
- **THEN** none of those sandboxes is stopped
