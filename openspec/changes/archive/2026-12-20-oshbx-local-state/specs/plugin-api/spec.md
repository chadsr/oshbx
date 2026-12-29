# Spec Delta

## MODIFIED Requirements

### Requirement: Declarations

While oshbx sources `plugin.sh`, a plugin MAY call `oshbx_harness CMD [ARG...]`, `oshbx_driver [COMPUTE_DRIVER]`,
`oshbx_mount VOLUME DIR [ro]` and `oshbx_persist DIR`.
A harness SHALL NOT call `oshbx_driver`, and at most one driver plugin SHALL be on.
A declaration that is incomplete, or that repeats one made before, SHALL stop oshbx and print the two.
A name with a blank or a quote, or a directory that is not absolute or has a blank, SHALL stop oshbx,
which prints the value.

#### Scenario: A directory persisted twice

- **WHEN** two declarations persist the same directory
- **THEN** oshbx stops and names the two

#### Scenario: A mode that is not allowed

- **WHEN** a hook calls `oshbx_mount` with a third argument other than `ro`
- **THEN** oshbx stops and prints the form `oshbx_mount VOLUME DIR [ro]`

#### Scenario: A name with a blank in it

- **WHEN** a plugin calls `oshbx_mount` or `oshbx_persist` with a name or a directory that contains a blank or a quote
- **THEN** oshbx stops and names the value

#### Scenario: A name of a compute driver that is not one

- **WHEN** a plugin calls `oshbx_driver` with a name that is not a lowercase letter, then lowercase letters,
  digits and `-`
- **THEN** oshbx stops and names the value

#### Scenario: A suffix

- **WHEN** a plugin calls `oshbx_persist` with a second argument
- **THEN** oshbx stops and prints the form `oshbx_persist DIR`

### Requirement: A named compute driver

A driver plugin MAY name the compute driver it's for,
with the value the gateway uses. oshbx SHALL then provide that plugin with every driver hook it doesn't define itself,
and a hook the plugin defines SHALL replace the one provided.
The hooks provided SHALL run the compute driver as the command.
They SHALL name it in the driver configuration for OpenShell and in what they say,
and offer `compute_driver_diagnose QUESTION` to its `diagnose` hook.
A hook MAY read `COMPUTE_DRIVER`.

#### Scenario: A plugin without hooks

- **WHEN** a session starts with a plugin that declares a compute driver whose command answers like Docker
  and defines no driver hook
- **THEN** oshbx builds the image chain and prepares the volumes a plugin mounts through that command,
  and it prunes images through it as well

#### Scenario: The key of the driver configuration

- **WHEN** a plugin declares a compute driver and oshbx creates a sandbox for a plugin that mounts a volume
- **THEN** oshbx keys the driver configuration it passes by that name

#### Scenario: A hook of the plugin replaces one

- **WHEN** the plugin defines a driver hook
- **THEN** that hook runs in place of the one oshbx provides

#### Scenario: A driver without a name

- **WHEN** a plugin calls `oshbx_driver` without a name
- **THEN** it provides its own driver hooks, and one it doesn't define isn't there

## REMOVED Requirements

### Requirement: The suffix of a synced directory is oshbx's own

**Reason**: A persisted directory has no suffix.
`oshbx_persist DIR` names the directory alone.
**Migration**: None.
Drop the second argument. oshbx stops and prints the form when a plugin keeps it.
