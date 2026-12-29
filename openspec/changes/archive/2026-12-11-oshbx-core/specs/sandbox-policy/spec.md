# sandbox-policy Specification (Delta)

## Purpose

oshbx creates a sandbox with one policy file.
It assembles that file from the static half of its base and the network rules every agent and plugin brings.
That file is checked offline before the sandbox exists.

## ADDED Requirements

### Requirement: Assembly at each start

Before oshbx creates or keeps a sandbox, it SHALL assemble its policy in the scratch folder.
It starts with the static half from `bases/<base>/policy.yaml`.
Then it adds `network_policies:` with the entries of every `network.yaml` of the agents that are on,
then those of the plugins, in name order.

#### Scenario: An agent and a plugin with rules

- **WHEN** the agent `opencode` and the plugin `mise` are on and both have a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then the entries of `opencode`, then those of `mise`

### Requirement: Form of a network fragment

A `network.yaml` SHALL contain the entries that go under `network_policies:` and nothing else,
each indented by two spaces, with keys of the form `<name>_<purpose>`.

#### Scenario: A fragment of the mise plugin

- **WHEN** someone reads the `network.yaml` of the `mise` plugin
- **THEN** each of its keys starts with `mise_`

### Requirement: No middlewares in a fragment

A fragment SHALL NOT declare network middlewares.
A fragment with a `network_middlewares:` line at its top level SHALL stop oshbx, which gives the file.

#### Scenario: A middleware declared

- **WHEN** a `network.yaml` holds a `network_middlewares:` line at its top level
- **THEN** oshbx stops and names the file

### Requirement: A key that appears twice

A key that appears in two fragments SHALL stop oshbx, which gives both files.

#### Scenario: Two plugins, one key

- **WHEN** the fragments of two plugins both hold the key `tools_download`
- **THEN** oshbx stops and names the two files

### Requirement: The static half alone in the base

A base's `policy.yaml` SHALL contain the static half and nothing else.
A `network_policies:` key in it SHALL stop oshbx, which gives the file.

#### Scenario: Rules in the base

- **WHEN** a base's `policy.yaml` holds `network_policies:`
- **THEN** oshbx stops and names the file

### Requirement: Landlock always on

Each base SHALL require Landlock.
The sandbox never runs without the filesystem rules and fails to start instead.

#### Scenario: The base

- **WHEN** someone reads the `policy.yaml` of the `alpine` base
- **THEN** `landlock.compatibility` is `hard_requirement`

### Requirement: Mounts without write access join the policy

oshbx SHALL add the target of every mount without write access to the `read_only` list of the static half, each once.
When there are mounts without write access and that list isn't a flow sequence on one line,
oshbx SHALL stop and give the file.

#### Scenario: A mount without write access

- **WHEN** a plugin mounts a volume at `/mnt/tools` without write access
- **THEN** `/mnt/tools` is in the assembled policy's `read_only` list, once

#### Scenario: A list oshbx can't extend

- **WHEN** a base's `policy.yaml` writes `read_only` as one item per line
  and a plugin declares a mount without write access
- **THEN** oshbx stops and names the file

### Requirement: Linted before creation

oshbx SHALL run `openshell policy lint`, which works without a gateway,
on the assembled policy before it creates a sandbox.
A policy that doesn't lint SHALL stop oshbx, and oshbx SHALL NOT create a sandbox.

#### Scenario: The assembled policy isn't valid

- **WHEN** the assembled policy doesn't pass the lint
- **THEN** oshbx stops with what the lint printed, and it doesn't create a sandbox

### Requirement: The policy is part of the marker

The assembled policy SHALL be part of the layout marker, so that a changed rule replaces the sandbox at its next start.

#### Scenario: A rule added

- **WHEN** a plugin adds an endpoint to its `network.yaml`
- **THEN** oshbx replaces the sandbox at its next start, after its pull
