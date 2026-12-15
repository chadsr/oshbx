# Spec Delta

## MODIFIED Requirements

### Requirement: Declarations

While `plugin.sh` is sourced, an agent or plugin MAY call `oshbx_agent CMD [ARG...]`, `oshbx_driver [COMPUTE_DRIVER]`,
`oshbx_mount VOLUME DIR [ro]` and `oshbx_persist DIR SUFFIX`.
Only a plugin MAY call `oshbx_driver`, and at most one driver plugin SHALL be on.
A declaration that is incomplete, or that repeats one made before, SHALL stop oshbx and name the two.
A name with a blank or a quote in it, and a directory that is not an absolute path without blanks, SHALL stop oshbx,
which names the value.

#### Scenario: A directory persisted twice

- **WHEN** two declarations persist the same directory
- **THEN** oshbx stops and names the two

#### Scenario: A mode that is not allowed

- **WHEN** `oshbx_mount` is called with a third argument other than `ro`
- **THEN** oshbx stops and prints the form `oshbx_mount VOLUME DIR [ro]`

#### Scenario: A name with a blank in it

- **WHEN** `oshbx_mount` or `oshbx_persist` is called with a name or a directory that holds a blank or a quote
- **THEN** oshbx stops and names the value

#### Scenario: A name of a compute driver that is not one

- **WHEN** `oshbx_driver` is called with a name that is not a lowercase letter, then lowercase letters, digits and `-`
- **THEN** oshbx stops and names the value

## ADDED Requirements

### Requirement: A named compute driver

A driver plugin MAY name the compute driver it is for,
with the value the gateway is set to. oshbx SHALL then provide
that plugin with every driver hook it does not define itself,
and a hook the plugin defines SHALL replace the one provided.
The hooks provided SHALL run the compute driver as the command,
name it in the driver configuration they pass to OpenShell and in what they say,
and offer `compute_driver_diagnose QUESTION` to its `diagnose` hook.
A hook MAY read `COMPUTE_DRIVER`.

#### Scenario: A plugin without hooks

- **WHEN** a plugin names a compute driver whose command answers like Docker, defines no driver hook,
  and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and prunes images through that command

#### Scenario: The key of the driver configuration

- **WHEN** a plugin names a compute driver and a sandbox is created with persisted volumes
- **THEN** the driver configuration oshbx passes is keyed by that name

#### Scenario: A hook of the plugin replaces one

- **WHEN** the plugin defines a driver hook
- **THEN** that hook runs in place of the one oshbx provides

#### Scenario: A driver without a name

- **WHEN** a plugin calls `oshbx_driver` without a name
- **THEN** it provides its own driver hooks, and one it does not define is not there
