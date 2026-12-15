# bundled-plugins Specification

## Purpose

The plugins that ship with oshbx, each knowing one tool: the Docker compute driver,
the tools of a repository through mise, the OpenSpec store a repository declares, the credentials in pass,
and the skills of the host.

## Requirements

### Requirement: The README of a bundled plugin

Each bundled plugin SHALL have a README that names what it needs on the host and in the sandbox, and what it declares.

#### Scenario: Needs and declarations

- **WHEN** the README of a bundled plugin is read
- **THEN** it names what the plugin needs on the host and in the sandbox, and what it declares

### Requirement: The Docker driver plugin

The `docker` plugin SHALL declare itself with `oshbx_driver docker` and define what is Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker,
manage Docker volumes and `--driver-config-json` mounts,
and check the Docker daemon and sandbox image in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` is not on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

### Requirement: The mise layer

The mise plugin SHALL bring a layer with `mise` and `/etc/profile.d/mise.sh`,
and an `image_built` check that runs `mise --version` in the final image.

#### Scenario: The check

- **WHEN** the final image is built with the plugin on
- **THEN** `mise --version` ran in it, with no network

### Requirement: The tools of a repository

When the repository has a mise config
(`mise.toml`, `.mise.toml`, `.mise/config.toml` or `.config/mise.toml`),
each push SHALL run `mise trust && mise install` in the sandbox.
A failure SHALL be a warning: the session starts without the tools.

#### Scenario: A repository with a config

- **WHEN** the repository has a `mise.toml` and a push runs
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: No config

- **WHEN** the repository has no mise config
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** the tools cannot be installed
- **THEN** oshbx warns, says to run `mise install` inside the sandbox, and the push goes on

### Requirement: The download hosts

The `network.yaml` of the mise plugin SHALL hold the hosts mise downloads tools from,
and they SHALL join the policy of every sandbox made with the plugin on.
A user who needs other hosts, such as a mirror, replaces that file with one naming them.

#### Scenario: The hosts

- **WHEN** a session starts with the mise plugin on
- **THEN** every host of the plugin's `network.yaml` is in the policy of the sandbox

#### Scenario: A mirror

- **WHEN** the `network.yaml` of the plugin names a mirror instead of the hosts it came with
- **THEN** the policy of the sandbox holds that mirror, and none of the hosts it came with

### Requirement: The openspec layer

The openspec plugin SHALL bring a layer with the `openspec` binary,
`OPENSPEC_TELEMETRY=0` and `/etc/profile.d/openspec.sh`, which holds it `readonly`.

#### Scenario: The binary runs

- **WHEN** the final image is built with the plugin on
- **THEN** `openspec --version` runs in it, with no network, and `OPENSPEC_TELEMETRY` is `0`

### Requirement: The store a repository declares

The openspec plugin SHALL declare an extra checkout for a repository whose `openspec/config.yaml` holds `store: ID`:
the checkout of that store on the host, at the path the host's `openspec context` names,
at `/sandbox/openspec-store-ID` in the sandbox, directly below the home, where it cannot be moved.

#### Scenario: A declared store

- **WHEN** a repository declares a store and `oshbx push` runs
- **THEN** the store is pushed to `/sandbox/openspec-store-ID` and registered in the sandbox

#### Scenario: A repository with specs of its own

- **WHEN** a repository's `openspec/config.yaml` holds no `store:`
- **THEN** no extra checkout is declared for it

### Requirement: The openspec configuration goes in

After each push the openspec plugin SHALL remove `/sandbox/.config/openspec`
and copy the host's `${XDG_CONFIG_HOME:-$HOME/.config}/openspec` there, following links.
When every checkout is pushed, it SHALL register each store in the sandbox.
A failure is a warning.

#### Scenario: The configuration of the host

- **WHEN** the host has an openspec configuration and a push runs
- **THEN** a copy of it is in the sandbox, and a file the agent planted there before is gone

### Requirement: A repository chooses its stores

A repository SHALL choose which stores are synced by the `store:` id in its `openspec/config.yaml`,
and the edits of the agent to that store SHALL come back into the checkout of the host.
The README SHALL say to open a repository with oshbx only when it is trusted with that.

#### Scenario: The README says so

- **WHEN** the README of the openspec plugin is read
- **THEN** it says that a repository chooses which stores are synced,
  and to open a repository only when it is trusted with that

### Requirement: The credentials in pass

The pass plugin SHALL give, in its `secret` hook, each credential no other plugin names:
the entry `openshell/NAME` of the password store, at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
It is asked last.

#### Scenario: An entry no plugin names

- **WHEN** a profile names a credential that no plugin names and the entry exists
- **THEN** its value comes from `pass show openshell/NAME`

#### Scenario: A missing entry

- **WHEN** the entry does not exist
- **THEN** the setup stops and names `pass insert openshell/NAME`

#### Scenario: pass cannot show it

- **WHEN** `pass show` fails
- **THEN** the setup stops and says that `pass` cannot show the entry

### Requirement: The skills of the host

After each push the skills plugin SHALL remove `/sandbox/.agents/skills`
and copy the host's `$HOME/.agents/skills` there, following the link when it is one.
Without that directory, it SHALL warn that the sandbox runs without skills.

#### Scenario: Skills go in

- **WHEN** the host has `$HOME/.agents/skills` and a push runs
- **THEN** a copy of it is at `/sandbox/.agents/skills`, and a skill the agent planted there before is gone

#### Scenario: No skills

- **WHEN** the host has no `$HOME/.agents/skills`
- **THEN** oshbx warns that the sandbox runs without skills

### Requirement: The host's skills and configuration go in through their plugins

The skills and the OpenSpec configuration of the host SHALL reach the sandbox only through the plugins that bring them.
With a plugin off, nothing is copied for it.

#### Scenario: Both plugins off

- **WHEN** neither the skills nor the openspec plugin is on
- **THEN** a push copies no skills and no OpenSpec configuration

### Requirement: The Podman driver plugin

The `podman` plugin SHALL declare itself with `oshbx_driver podman` and define what is Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman,
manage Podman volumes and `--driver-config-json` mounts keyed `podman`,
and check Podman and the sandbox image in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` is not, and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and creates the sandbox through `podman`,
  and passes a driver configuration keyed `podman`

#### Scenario: Two driver plugins on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops and names the two
