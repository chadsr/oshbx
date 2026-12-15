# diagnose Specification

## Purpose

`oshbx diagnose`: one command that checks every link a session needs and names the fix of each one that fails,
so that nobody has to guess which piece is missing.

## Requirements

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

### Requirement: Each failure names its fix

A failed link SHALL print `FAIL NAME: REMEDY`, with the remedy that fixes it.

#### Scenario: Links missing

- **WHEN** Docker is not running and a profile has no provider
- **THEN** oshbx prints a line for each that names its fix, and the exit status is 1

### Requirement: It goes on after a failure

A failed link SHALL NOT stop the checks.
Every one that fails is named.

#### Scenario: The CLI is missing

- **WHEN** the OpenShell CLI is not found
- **THEN** the other links are still checked and reported

### Requirement: The profiles

With no profile, `oshbx diagnose` SHALL fail and name the profiles directory.
With a profile changed or added since the last setup, it SHALL fail and say to run `oshbx setup`.
Otherwise it SHALL say the profiles are as last set up.

#### Scenario: Changed since the setup

- **WHEN** a profile changed since the last `oshbx setup`
- **THEN** `oshbx diagnose` fails on the profiles and says to run `oshbx setup`

### Requirement: A missing image is pending

A missing image SHALL be no failure: oshbx SHALL print `pending image: built at the next oshbx`,
since the next session builds it.

#### Scenario: No image yet

- **WHEN** `oshbx diagnose` runs before any image was built
- **THEN** the image line says it is pending, and that line is no failure

### Requirement: No agent on

With no agent on, `oshbx diagnose` SHALL report a failure and name the agents folder.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no agent is on
- **THEN** it reports the failure, names the agents folder, and the exit status is 1

### Requirement: No credential in the output

`oshbx diagnose` SHALL NOT print the value of a credential, whatever a plugin knows.

#### Scenario: A set-up machine

- **WHEN** `oshbx diagnose` runs on a machine where a plugin holds a credential
- **THEN** the output does not contain that value

### Requirement: The checks of agents and plugins

After the checks of the core, the `diagnose` hook of every agent and plugin that is on SHALL run,
and each of its failures SHALL count.

#### Scenario: A plugin's link

- **WHEN** the `diagnose` hook of a plugin reports a failure
- **THEN** `oshbx diagnose` ends with status 1
