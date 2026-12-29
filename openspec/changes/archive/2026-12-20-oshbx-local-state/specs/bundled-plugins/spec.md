# Spec Delta

## MODIFIED Requirements

### Requirement: The Docker driver plugin

The `docker` plugin SHALL call `oshbx_driver docker` and define what's Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Docker.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts.
The check of the Docker daemon and sandbox image goes in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` isn't on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

#### Scenario: No plugin that mounts

- **WHEN** `plugins/docker` is on and no plugin mounts a volume
- **THEN** oshbx builds the image chain with Docker,
  and it creates the sandbox without making a volume and without passing a driver configuration

### Requirement: The Podman driver plugin

The `podman` plugin SHALL call `oshbx_driver podman` and define what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman.
It SHALL manage the volumes a plugin mounts and their `--driver-config-json` mounts keyed `podman`.
The check of Podman and the sandbox image goes in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` isn't, and a session starts
- **THEN** oshbx builds the image chain and creates the sandbox through `podman`,
  and passes no driver configuration when no plugin mounts a volume

#### Scenario: A plugin that mounts

- **WHEN** `plugins/podman` is on and a plugin mounts a volume
- **THEN** oshbx prepares that volume and passes a driver configuration keyed `podman`

#### Scenario: Docker and Podman on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops and names the two
