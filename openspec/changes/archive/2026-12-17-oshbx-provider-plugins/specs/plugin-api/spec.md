# Spec Delta

## MODIFIED Requirements

### Requirement: Anatomy of an agent or plugin

An agent SHALL be a directory with a `plugin.sh`.
A plugin SHALL be a directory with at least one of `plugin.sh`, `sandbox.sh`, `image/`,
`network.yaml` or `profile.yaml`.
Either MAY hold a `sandbox.sh` with functions that run in the sandbox, an `image/` directory with an image layer,
a `network.yaml` with network rules, and a `README.md`.
A plugin alone MAY hold a `profile.yaml`, a provider profile of OpenShell.

#### Scenario: The smallest plugin

- **WHEN** a plugin directory holds `plugin.sh` and nothing else, or `image/`,
  `network.yaml` or `profile.yaml` and nothing else
- **THEN** it loads, and oshbx builds a layer when `image/` is present

#### Scenario: Everything

- **WHEN** a directory holds `plugin.sh`, `sandbox.sh`, `image/` and `network.yaml`
- **THEN** oshbx builds its layer and adds its rules to the policy

#### Scenario: A plugin that a profile alone doesn't make

- **WHEN** a plugin directory contains a file that is none of the five
- **THEN** oshbx stops and names the plugin, its directory and the five files

## ADDED Requirements

### Requirement: A plugin and an agent don't share a name

An agent and a plugin that are on SHALL NOT have one name. oshbx keeps one directory,
one set of hooks and one set of credentials by name, and `oshbx plugins enable` resolves a name to an agent first.
A plugin named as an agent that is on SHALL stop oshbx, which gives the agent and both directories.

#### Scenario: A plugin named as an agent

- **WHEN** a plugin that is on has the name of an agent that is on
- **THEN** oshbx stops and names the agent and both directories

#### Scenario: No bundled plugin is named as a bundled agent

- **WHEN** someone lists the names of `agents/` and of `plugins/`
- **THEN** no name is in both
