# Spec Delta

## MODIFIED Requirements

### Requirement: Every link is checked

`oshbx diagnose` SHALL check, each on its own line: the OpenShell CLI, the gateway, the profiles,
the provider of each profile, that an agent is on, and the sandbox source
(`from=` or `template=`) or active driver plugin.
When `plugins/docker` or `plugins/podman` is on,
its `diagnose` hook SHALL check its compute driver and the sandbox image.
When a driver plugin that names a compute driver is on, oshbx SHALL also check that the gateway runs it.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

#### Scenario: Podman is not running

- **WHEN** `plugins/podman` is on and Podman cannot run a container
- **THEN** oshbx prints a line that names its fix, and the exit status is 1

#### Scenario: Another compute driver on the gateway

- **WHEN** `plugins/docker` is on and the gateway runs `podman`
- **THEN** oshbx prints a line that names the two and their fix, and the exit status is 1

#### Scenario: The gateway does not say

- **WHEN** the gateway does not say which compute driver it runs
- **THEN** oshbx prints a line that says so, and it is no failure
