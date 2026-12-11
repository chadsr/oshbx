# sandbox-policy Specification (Delta)

## Purpose

The one policy file a sandbox is created with, which oshbx assembles from the static half of its base and the network rules every agent and plugin brings, and checks offline before the sandbox exists.

## ADDED Requirements

### Requirement: Assembly at each start

Before a sandbox is created or kept, oshbx SHALL assemble its policy in the scratch folder: the static half from `bases/<base>/policy.yaml`, then `network_policies:` with the entries of every `network.yaml` of the agents that are on, then those of the plugins, in name order.

#### Scenario: Two bring rules

- **WHEN** the agent `opencode` and the plugin `mise` are on and both have a `network.yaml`
- **THEN** the assembled policy holds the base's static half, then the entries of `opencode`, then those of `mise`

### Requirement: Form of a network fragment

A `network.yaml` SHALL hold only the entries that go under `network_policies:`, each indented by two spaces, with keys of the form `<name>_<purpose>`.

#### Scenario: A fragment of the mise plugin

- **WHEN** the `network.yaml` of the `mise` plugin is read
- **THEN** each of its keys starts with `mise_`

### Requirement: No middlewares in a fragment

A fragment SHALL NOT declare network middlewares. A fragment with a `network_middlewares:` line at its top level SHALL stop oshbx, which names the file.

#### Scenario: A middleware declared

- **WHEN** a `network.yaml` holds a `network_middlewares:` line at its top level
- **THEN** oshbx stops and names the file

### Requirement: A key that appears twice

A key that appears in two fragments SHALL stop oshbx, which names both files.

#### Scenario: Two plugins, one key

- **WHEN** the fragments of two plugins both hold the key `tools_download`
- **THEN** oshbx stops and names the two files

### Requirement: The static half alone in the base

A base's `policy.yaml` SHALL hold the static half only. A `network_policies:` key in it SHALL stop oshbx, which names the file.

#### Scenario: Rules in the base

- **WHEN** a base's `policy.yaml` holds `network_policies:`
- **THEN** oshbx stops and names the file

### Requirement: Landlock is a hard requirement

Each base SHALL make Landlock a hard requirement: the sandbox never runs without the filesystem rules and fails to start instead.

#### Scenario: The base

- **WHEN** the `policy.yaml` of the `alpine` base is read
- **THEN** `landlock.compatibility` is `hard_requirement`

### Requirement: Read-only mounts join the policy

oshbx SHALL add the target of every read-only mount to the `read_only` list of the static half, each once. When there are read-only mounts and that list is not a flow sequence on one line, oshbx SHALL stop and name the file.

#### Scenario: A read-only mount

- **WHEN** a plugin mounts a volume read-only at `/mnt/tools`
- **THEN** `/mnt/tools` is in the assembled policy's `read_only` list, once

#### Scenario: A list that cannot be extended

- **WHEN** a base's `policy.yaml` writes `read_only` as one item per line and a read-only mount is declared
- **THEN** oshbx stops and names the file

### Requirement: Linted before creation

oshbx SHALL run `openshell policy lint`, which needs no gateway, on the assembled policy before it creates a sandbox. A policy that does not lint SHALL stop oshbx, and no sandbox SHALL be created.

#### Scenario: The assembled policy is not valid

- **WHEN** the assembled policy does not pass the lint
- **THEN** oshbx stops with what the lint printed, and no sandbox is created

### Requirement: The policy is part of the marker

The assembled policy SHALL be part of the layout marker, so that a changed rule replaces the sandbox at its next start.

#### Scenario: A rule added

- **WHEN** a plugin adds an endpoint to its `network.yaml`
- **THEN** the sandbox is replaced at its next start, after its pull
