# Spec Delta

## MODIFIED Requirements

### Requirement: Checks of every link

`oshbx diagnose` SHALL check each link a session needs and print one line per check.
The lines cover the `openshell` command, the gateway, and the profiles.
For each profile they give its provider.
They also cover whether a harness is on, and whether the sandbox source
(`from=` or `template=`) or an active driver plugin exists.

#### Scenario: All in place

- **WHEN** every link is in place
- **THEN** each line says `ok` and the exit status is 0

### Requirement: No harness on

With no harness on, `oshbx diagnose` SHALL report a failure and say to run `oshbx plugins enable <harness>`.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no harness is on
- **THEN** its output has the failure and the command `oshbx plugins enable <harness>`, and its exit status is 1

### Requirement: The checks of plugins

After the checks of the core, the `diagnose` hook of every plugin that is on SHALL run,
and each of its failures SHALL count.

#### Scenario: A plugin's link

- **WHEN** the `diagnose` hook of a plugin reports a failure
- **THEN** `oshbx diagnose` ends with status 1

## RENAMED Requirements

- FROM: `### Requirement: No agent on`
- TO: `### Requirement: No harness on`
- FROM: `### Requirement: The checks of agents and plugins`
- TO: `### Requirement: The checks of plugins`
