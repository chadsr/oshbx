# Spec Delta

## MODIFIED Requirements

### Requirement: The Docker driver plugin

The `docker` plugin SHALL call `oshbx_driver docker` and define what's Docker's alone:
the build arguments of BuildKit and the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver,
it SHALL build local image chains with Docker and manage Docker volumes and `--driver-config-json` mounts.
It SHALL also check the Docker daemon and sandbox image in `oshbx diagnose`.

#### Scenario: Optional Docker driver

- **WHEN** `plugins/docker` isn't on and `config` sets `from=` or `template=`
- **THEN** oshbx creates and runs sandboxes without invoking `docker` or passing `--driver-config-json`

## ADDED Requirements

### Requirement: The Podman driver plugin

The `podman` plugin SHALL call `oshbx_driver podman` and define what's Podman's alone:
the question of its `diagnose` hook.
Through what oshbx provides for a named compute driver, it SHALL build local image chains with Podman.
It SHALL manage Podman volumes and `--driver-config-json` mounts keyed `podman`.
It SHALL also check Podman and the sandbox image in `oshbx diagnose`.

#### Scenario: Podman instead of Docker

- **WHEN** `plugins/podman` is on, `plugins/docker` isn't, and a session starts
- **THEN** oshbx builds the image chain, prepares the volumes and creates the sandbox through `podman`,
  and passes a driver configuration keyed `podman`

#### Scenario: Docker and Podman on

- **WHEN** `plugins/docker` and `plugins/podman` are both on
- **THEN** oshbx stops and names the two
