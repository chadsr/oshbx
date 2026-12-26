# Spec Delta

## ADDED Requirements

### Requirement: The picks of a session

`oshbx diagnose` SHALL check the default harness and the default credential plugin as a session picks them,
and report what each pick stops on.
With no credential plugin on while a profile that is on needs a credential, it SHALL report a failure.

#### Scenario: A default that is no harness

- **WHEN** `config` holds `harness=foo` and `oshbx diagnose` runs
- **THEN** a line fails with `foo is not a harness` and names the harnesses that are on

#### Scenario: No credential plugin on

- **WHEN** a profile that is on needs a credential, no credential plugin is on, and `oshbx diagnose` runs
- **THEN** a line fails and names the credential plugins there are

#### Scenario: A credential that isn't needed

- **WHEN** `docker-mcp` alone brings a profile, its credential is optional, no credential plugin is on,
  and `oshbx diagnose` runs
- **THEN** no line fails for the credential

### Requirement: A copy source that is missing

For each `copy` line of a plugin that is on whose source isn't on the machine,
`oshbx diagnose` SHALL print a note that gives the plugin and the path and says that the agent runs without it.
The note SHALL NOT make `diagnose` fail.

#### Scenario: No configuration on the machine

- **WHEN** `claude` is on, the host has no `~/.claude`, and `oshbx diagnose` runs
- **THEN** its output has `claude: no ~/.claude on this machine, the agent runs without it`,
  and this note isn't what makes it fail

## MODIFIED Requirements

### Requirement: It goes on after a failure

A failed link SHALL NOT stop the checks.
Each link that fails SHALL appear in the output.
When one did, the last line SHALL say that a check failed and to run `oshbx diagnose` again.

#### Scenario: The `OpenShell` command is missing

- **WHEN** the `openshell` command isn't found
- **THEN** the other links are still checked and reported

#### Scenario: The closing line

- **WHEN** a check fails
- **THEN** the output ends with `a check failed: fix it, then run oshbx diagnose again`

### Requirement: The profiles

With no profile, `oshbx diagnose` SHALL fail, give the profiles directory and say to run `oshbx plugins enable NAME`,
naming the plugins that bring a profile and are off.
With a profile changed or added since the last setup, it SHALL fail with each of them in its message,
which says to run `oshbx setup`.
Otherwise it SHALL say the profiles are as last set up.

#### Scenario: No profile

- **WHEN** the profiles directory is empty and no plugin that is on brings a profile
- **THEN** `oshbx diagnose` fails on the profiles, gives the directory and says `oshbx plugins enable anthropic`

#### Scenario: Changed since the setup

- **WHEN** the profile `github` changed since the last `oshbx setup`
- **THEN** `oshbx diagnose` fails on the profiles with `github` in its message, which says to run `oshbx setup`

#### Scenario: A profile of a plugin

- **WHEN** a plugin that is on brings a profile and the profiles directory is empty
- **THEN** `oshbx diagnose` gives the provider of that profile, and doesn't fail for a missing profile

### Requirement: No harness on

With no harness on, `oshbx diagnose` SHALL report a failure and say to run `oshbx plugins enable NAME`,
naming the bundled harnesses.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no harness is on
- **THEN** its output has the failure and the command `oshbx plugins enable claude`, and its exit status is 1
