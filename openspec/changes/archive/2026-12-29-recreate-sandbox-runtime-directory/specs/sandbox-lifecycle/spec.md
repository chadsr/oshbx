# Spec Delta

## ADDED Requirements

### Requirement: The runtime directory of a sandbox

OpenShell keeps a directory per sandbox under `$XDG_RUNTIME_DIR/os-s/s/<id>` and mounts it into the sandbox.
A reboot removes it, and OpenShell doesn't make it again at a start.
Before oshbx asks OpenShell to start a sandbox,
it SHALL make that directory when `$XDG_RUNTIME_DIR/os-s` exists and the directory of the sandbox is missing.
When `$XDG_RUNTIME_DIR/os-s` doesn't exist, oshbx SHALL make nothing.
A directory that exists stays as it is.

#### Scenario: The directory is gone

- **WHEN** the sandbox exists, `$XDG_RUNTIME_DIR/os-s` exists and the directory of the sandbox under it doesn't
- **THEN** oshbx makes the directory before it asks OpenShell to start the sandbox, and the sandbox starts

#### Scenario: OpenShell keeps no runtime state there

- **WHEN** `$XDG_RUNTIME_DIR/os-s` doesn't exist
- **THEN** oshbx makes nothing

#### Scenario: The directory exists

- **WHEN** the directory of the sandbox exists and holds files of OpenShell
- **THEN** oshbx changes nothing in it

### Requirement: The ways out when the sandbox doesn't start

`oshbx pull` needs the sandbox to run.
When oshbx must replace a sandbox because it doesn't start, oshbx SHALL NOT give `oshbx pull` as a way out.
It SHALL say that the sandbox doesn't start and that its work can't be read,
and give `oshbx diagnose` and `oshbx discard`.

#### Scenario: It doesn't start

- **WHEN** oshbx must replace the sandbox because it doesn't start,
  and the sandbox has work that wasn't pulled or that oshbx can't read
- **THEN** oshbx doesn't delete anything.
  It says that the sandbox doesn't start and that its work can't be read, and gives `oshbx diagnose` and `oshbx discard`
