# Spec Delta

## MODIFIED Requirements

### Requirement: Checks of every link

`oshbx diagnose` SHALL check each link a session needs and print one line per check.
The lines cover the `openshell` command, the gateway, and the profiles.
For each profile they give its provider.
They also cover whether an agent is on, and whether the sandbox source
(`from=` or `template=`) or an active driver plugin exists.
When `plugins/docker` or `plugins/podman` is on,
its `diagnose` hook SHALL check its compute driver and the sandbox image.
When a driver plugin that declares a compute driver is on, oshbx SHALL also check that the gateway runs it.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

#### Scenario: Podman isn't running

- **WHEN** `plugins/podman` is on and Podman can't run a container
- **THEN** oshbx prints a line with the fix, and the exit status is 1

#### Scenario: Another compute driver on the gateway

- **WHEN** `plugins/docker` is on and the gateway runs `podman`
- **THEN** oshbx prints a line that gives the two and their fix, and the exit status is 1

#### Scenario: The gateway doesn't say

- **WHEN** the gateway doesn't say which compute driver it runs
- **THEN** oshbx prints a line that says so, and it's no failure
