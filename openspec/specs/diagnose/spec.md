# diagnose Specification

## Purpose

`oshbx diagnose`: one command that checks every link a session needs and names the fix of each one that fails.
Nobody has to guess then which piece is missing.

## Requirements

### Requirement: Checks of every link

`oshbx diagnose` SHALL check each link a session needs and print one line per check.
The lines cover the `openshell` command, the gateway, and the profiles.
For each profile they give its provider.
They also cover whether a harness is on, and whether the sandbox source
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

### Requirement: A missing image is pending

A missing image SHALL be no failure: oshbx SHALL print `pending image: built at the next oshbx`,
since the next session builds it.

#### Scenario: No image yet

- **WHEN** `oshbx diagnose` runs and no image exists yet
- **THEN** the image line says it's pending, and that line is no failure

### Requirement: No harness on

With no harness on, `oshbx diagnose` SHALL report a failure and say to run `oshbx plugins enable NAME`,
naming the bundled harnesses.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no harness is on
- **THEN** its output has the failure and the command `oshbx plugins enable claude`, and its exit status is 1

### Requirement: No credential in the output

`oshbx diagnose` SHALL NOT print the value of a credential, whatever a plugin knows.

#### Scenario: A set-up machine

- **WHEN** `oshbx diagnose` runs on a machine where a plugin has a credential
- **THEN** the output doesn't contain that value

### Requirement: The checks of plugins

After the checks of the core, the `diagnose` hook of every plugin that is on SHALL run,
and each of its failures SHALL count.

#### Scenario: A plugin's link

- **WHEN** the `diagnose` hook of a plugin reports a failure
- **THEN** `oshbx diagnose` ends with status 1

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

For each `copy` line of a plugin that is on, `oshbx diagnose` SHALL print a note when the source isn't on the machine.
The note gives the plugin and the path, and says that the agent runs without it.
The note SHALL NOT make `diagnose` fail.

#### Scenario: No configuration on the machine

- **WHEN** `claude` is on, the host has no `~/.claude`, and `oshbx diagnose` runs
- **THEN** its output has `claude: no ~/.claude on this machine, the agent runs without it`,
  and this note isn't what makes it fail

### Requirement: The sandbox policy

`oshbx diagnose` SHALL assemble the policy from the base and the network fragments and lint it,
as a session does before it makes a sandbox.
It SHALL print one line: `ok    sandbox policy`, or the failure with what stopped it.
A failed policy SHALL count as a failed check and SHALL NOT stop the other checks.

#### Scenario: The policy passes

- **WHEN** every fragment is in its form and the assembled policy passes the lint
- **THEN** the line says `ok    sandbox policy`

#### Scenario: An indented fragment

- **WHEN** a `*.yaml` drop-in of a plugin is indented by two spaces
- **THEN** the line fails with the path of the drop-in, the checks after it are still reported, and the exit status is 1
