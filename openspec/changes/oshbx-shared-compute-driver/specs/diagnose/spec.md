# Spec Delta

## MODIFIED Requirements

### Requirement: Every link is checked

`oshbx diagnose` SHALL check, each on its own line: the OpenShell CLI, the gateway, the profiles,
the provider of each profile, that an agent is on, and the sandbox source
(`from=` or `template=`) or active driver plugin.
When `plugins/docker` or `plugins/podman` is on,
its `diagnose` hook SHALL check its compute driver and the sandbox image.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

#### Scenario: Podman is not running

- **WHEN** `plugins/podman` is on and Podman cannot run a container
- **THEN** oshbx prints a line that names its fix, and the exit status is 1
