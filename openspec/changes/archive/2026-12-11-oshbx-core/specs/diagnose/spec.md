# diagnose Specification (Delta)

## Purpose

`oshbx diagnose`: one command that checks every link a session needs and names the fix of each one that fails,
so that nobody has to guess which piece is missing.

## ADDED Requirements

### Requirement: Checks of every link

`oshbx diagnose` SHALL check each link on its own line.
The lines cover the `openshell` command, the gateway, Docker, and the profiles.
For each profile they give its provider.
They also cover whether an agent is on, and whether the image is there.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

### Requirement: The fix of each failure

A failed link SHALL print `FAIL NAME: REMEDY`, with the remedy that fixes it.

#### Scenario: Links missing

- **WHEN** Docker isn't running and a profile has no provider
- **THEN** oshbx prints a line for each with its fix, and the exit status is 1

### Requirement: It goes on after a failure

A failed link SHALL NOT stop the checks.
Each link that fails SHALL appear in the output.

#### Scenario: The `OpenShell` command is missing

- **WHEN** the `openshell` command isn't found
- **THEN** the other links are still checked and reported

### Requirement: The profiles

With no profile, `oshbx diagnose` SHALL fail and give the profiles directory.
With a profile changed or added since the last setup, it SHALL fail and say to run `oshbx setup`.
Otherwise it SHALL say the profiles are as last set up.

#### Scenario: Changed since the setup

- **WHEN** a profile changed since the last `oshbx setup`
- **THEN** `oshbx diagnose` fails on the profiles and says to run `oshbx setup`

### Requirement: A missing image is pending

A missing image SHALL be no failure: oshbx SHALL print `pending image: built at the next oshbx`,
since the next session builds it.

#### Scenario: No image yet

- **WHEN** `oshbx diagnose` runs and no image exists yet
- **THEN** the image line says it's pending, and that line is no failure

### Requirement: No agent on

With no agent on, `oshbx diagnose` SHALL report a failure and give the agents folder.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no agent is on
- **THEN** it reports the failure, names the agents folder, and the exit status is 1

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
