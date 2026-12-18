# diagnose Specification

## Purpose

`oshbx diagnose`: one command that checks every link a session needs and names the fix of each one that fails,
so that nobody has to guess which piece is missing.

## Requirements

### Requirement: Checks of every link

`oshbx diagnose` SHALL check each link a session needs and print one line per check.
The lines cover the `openshell` command, the gateway, and the profiles.
For each profile they give its provider.
They also cover whether an agent is on, and whether the sandbox source
(`from=` or `template=`) or an active driver plugin exists.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

### Requirement: Checks of the compute driver

When `plugins/docker` or `plugins/podman` is on,
its `diagnose` hook SHALL check its compute driver and the sandbox image.
When a driver plugin that declares a compute driver is on, oshbx SHALL also check that the gateway runs it.

#### Scenario: Podman isn't running

- **WHEN** `plugins/podman` is on and Podman can't run a container
- **THEN** oshbx prints a line with the fix, and the exit status is 1

#### Scenario: Another compute driver on the gateway

- **WHEN** `plugins/docker` is on and the gateway runs `podman`
- **THEN** oshbx prints a line that gives the two and their fix, and the exit status is 1

#### Scenario: The gateway doesn't say

- **WHEN** the gateway doesn't say which compute driver it runs
- **THEN** oshbx prints a line that says so, and it's no failure

### Requirement: The fix of each failure

A failed link SHALL print `FAIL NAME: REMEDY`, with the remedy that fixes it.
The remedy of the gateway SHALL name how to ask for its service on Linux and on macOS.

#### Scenario: Links missing

- **WHEN** Docker isn't running and a profile has no provider
- **THEN** oshbx prints a line for each with its fix, and the exit status is 1

#### Scenario: The gateway doesn't answer

- **WHEN** the gateway doesn't answer
- **THEN** the remedy gives the service of systemd and the one of Homebrew

### Requirement: It goes on after a failure

A failed link SHALL NOT stop the checks.
Each link that fails SHALL appear in the output.

#### Scenario: The `OpenShell` command is missing

- **WHEN** the `openshell` command isn't found
- **THEN** the other links are still checked and reported

### Requirement: The profiles

With no profile, `oshbx diagnose` SHALL fail,
give the profiles directory and say to run `oshbx plugins enable <provider>`.
With a profile changed or added since the last setup, it SHALL fail and say to run `oshbx setup`.
Otherwise it SHALL say the profiles are as last set up.

#### Scenario: No profile

- **WHEN** the profiles directory is empty and no plugin that is on brings a profile
- **THEN** `oshbx diagnose` fails on the profiles, gives the directory and says to run `oshbx plugins enable <provider>`

#### Scenario: Changed since the setup

- **WHEN** a profile changed since the last `oshbx setup`
- **THEN** `oshbx diagnose` fails on the profiles and says to run `oshbx setup`

#### Scenario: A profile of a plugin

- **WHEN** a plugin that is on brings a profile and the profiles directory is empty
- **THEN** `oshbx diagnose` gives the provider of that profile, and doesn't fail for a missing profile

### Requirement: A missing image is pending

A missing image SHALL be no failure: oshbx SHALL print `pending image: built at the next oshbx`,
since the next session builds it.

#### Scenario: No image yet

- **WHEN** `oshbx diagnose` runs and no image exists yet
- **THEN** the image line says it's pending, and that line is no failure

### Requirement: No agent on

With no agent on, `oshbx diagnose` SHALL report a failure and say to run `oshbx plugins enable <agent>`.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no agent is on
- **THEN** its output has the failure and the command `oshbx plugins enable <agent>`, and its exit status is 1

### Requirement: No credential in the output

`oshbx diagnose` SHALL NOT print the value of a credential, whatever a plugin knows.

#### Scenario: A set-up machine

- **WHEN** `oshbx diagnose` runs on a machine where a plugin has a credential
- **THEN** the output doesn't contain that value

### Requirement: The checks of agents and plugins

After the checks of the core, the `diagnose` hook of every agent and plugin that is on SHALL run,
and each of its failures SHALL count.

#### Scenario: A plugin's link

- **WHEN** the `diagnose` hook of a plugin reports a failure
- **THEN** `oshbx diagnose` ends with status 1
