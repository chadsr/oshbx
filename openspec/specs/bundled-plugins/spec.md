# bundled-plugins Specification

## Purpose

The plugins bundled with oshbx each handle one tool.
Docker and Podman get a compute driver plugin.
The other plugins bring the tools of a repository through mise, the OpenSpec store a repository declares,
the credentials in pass, and the skills of the host.

## Requirements

### Requirement: The README of a bundled plugin

Each bundled plugin SHALL have a README that describes what it needs on the host and in the sandbox,
and what it declares.

#### Scenario: Needs and declarations

- **WHEN** someone reads the README of a bundled plugin
- **THEN** it describes what the plugin needs on the host and in the sandbox, and what it declares

### Requirement: The Docker driver plugin

The `docker` plugin SHALL call `oshbx_driver docker` and define what's Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker,
manage Docker volumes and `--driver-config-json` mounts,
and check the Docker daemon and sandbox image in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` isn't on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

### Requirement: The mise layer

The mise plugin SHALL bring a layer with `mise` and `/etc/profile.d/mise.sh`,
and an `image_built` check that runs `mise --version` in the final image.

#### Scenario: The check

- **WHEN** oshbx builds the final image with the plugin on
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

- **WHEN** oshbx can't install the tools
- **THEN** oshbx warns, says to run `mise install` inside the sandbox, and the push goes on

### Requirement: The download hosts

The `network.yaml` of the mise plugin SHALL hold the hosts mise downloads tools from,
and they SHALL join the policy of every sandbox made with the plugin on.
A user who needs other hosts, such as a mirror, replaces that file with one naming them.

#### Scenario: The hosts

- **WHEN** a session starts with the mise plugin on
- **THEN** every host of the plugin's `network.yaml` is in the policy of the sandbox

#### Scenario: A mirror

- **WHEN** the `network.yaml` of the plugin lists a mirror instead of the hosts it came with
- **THEN** the policy of the sandbox contains that mirror, and none of the hosts it came with

### Requirement: The openspec layer

The openspec plugin SHALL bring a layer with the `openspec` binary,
`OPENSPEC_TELEMETRY=0` and `/etc/profile.d/openspec.sh`, which holds it `readonly`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image with the plugin on
- **THEN** `openspec --version` runs in it, with no network, and `OPENSPEC_TELEMETRY` is `0`

### Requirement: The store a repository declares

The openspec plugin SHALL declare an extra checkout for a repository whose `openspec/config.yaml` holds `store: ID`.
The checkout of that store on the host, at the path the host's `openspec context` gives,
goes to `/sandbox/openspec-store-ID` in the sandbox, directly below the home, where it can't move.

#### Scenario: A declared store

- **WHEN** a repository declares a store and `oshbx push` runs
- **THEN** oshbx pushes the store to `/sandbox/openspec-store-ID`, and the plugin registers it in the sandbox

#### Scenario: A repository with specs of its own

- **WHEN** a repository's `openspec/config.yaml` has no `store:`
- **THEN** the plugin doesn't declare an extra checkout for it

### Requirement: The openspec configuration goes in

After each push the openspec plugin SHALL remove `/sandbox/.config/openspec`
and copy the host's `${XDG_CONFIG_HOME:-$HOME/.config}/openspec` there, following links.
After the push of every checkout, it SHALL register each store in the sandbox under the id the repository declares,
with the confirmation the command needs, since the sandbox has no terminal to answer.
A failure is a warning.

#### Scenario: The configuration of the host

- **WHEN** the host has an openspec configuration and a push runs
- **THEN** a copy of it's in the sandbox, and a file the agent planted there before no longer exists

#### Scenario: A store without identity metadata

- **WHEN** a repository declares a store that ignores `.openspec-store/` on the host, and a push runs
- **THEN** the sandbox has no `.openspec-store/store.yaml` for that store,
  and the plugin registers it there with `--id` set to the id the repository declares, and with `--yes`

### Requirement: A repository chooses its stores

A repository SHALL choose the stores to sync by the `store:` id in its `openspec/config.yaml`,
and the edits of the agent to that store SHALL come back into the checkout of the host.
The README SHALL say to open a repository with oshbx when it's trusted with that, and at no other time.

#### Scenario: The README says so

- **WHEN** someone reads the README of the openspec plugin
- **THEN** it says that a repository chooses the stores to sync, and to open a repository when it's trusted with that,
  and at no other time

### Requirement: The credentials in pass

The pass plugin SHALL give, in its `secret` hook, each credential the other plugins leave alone:
the entry `openshell/NAME` of the password store, at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
It's asked last.

#### Scenario: An entry for the pass plugin

- **WHEN** a profile gives a credential that the other plugins leave alone and the entry exists
- **THEN** its value comes from `pass show openshell/NAME`

#### Scenario: A missing entry

- **WHEN** the entry doesn't exist
- **THEN** the setup stops and names `pass insert openshell/NAME`

#### Scenario: pass can't show it

- **WHEN** `pass show` fails
- **THEN** the setup stops and says that `pass` can't show the entry

### Requirement: The skills of the host

After each push the skills plugin SHALL remove `/sandbox/.agents/skills`
and copy the host's `$HOME/.agents/skills` there, following the link when it's one.
Without that directory, it SHALL warn that the sandbox runs without skills.

#### Scenario: Skills go in

- **WHEN** the host has `$HOME/.agents/skills` and a push runs
- **THEN** a copy of it's at `/sandbox/.agents/skills`, and a skill the agent planted there before no longer exists

#### Scenario: No skills

- **WHEN** the host has no `$HOME/.agents/skills`
- **THEN** oshbx warns that the sandbox runs without skills

### Requirement: The host's skills and configuration go in through their plugins

The skills and the OpenSpec configuration of the host SHALL reach the sandbox through the plugins that bring them
and in no other way.
With a plugin off, its part doesn't go in.

#### Scenario: Both plugins off

- **WHEN** the skills plugin and the openspec plugin are both off
- **THEN** a push leaves the skills and the OpenSpec configuration of the host out

### Requirement: The Podman driver plugin

The `podman` plugin SHALL call `oshbx_driver podman` and define what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman,
manage Podman volumes and `--driver-config-json` mounts keyed `podman`,
and check Podman and the sandbox image in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` isn't, and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and creates the sandbox through `podman`,
  and passes a driver configuration keyed `podman`

#### Scenario: Docker and Podman on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops and names the two
