# Spec Delta

## MODIFIED Requirements

### Requirement: The sandbox is brought up to date

Before the push, a session SHALL check that the profiles are as `oshbx setup` left them,
that the gateway runs the compute driver of the plugin that is on, when the plugin names one,
that the command of that compute driver is there, that the image is current, and that the sandbox exists, runs,
and matches its layout marker.

#### Scenario: A profile changed

- **WHEN** a profile changed or was added since the last `oshbx setup`
- **THEN** the session stops before the sandbox is touched and says to run `oshbx setup`

#### Scenario: No Docker

- **WHEN** the `docker` command is not found
- **THEN** the session stops and says `docker not found`

#### Scenario: No compute driver

- **WHEN** the command of another compute driver that is on is not found
- **THEN** the session stops and says `<compute driver> not found`

#### Scenario: Another compute driver on the gateway

- **WHEN** the plugin that is on names a compute driver, and the gateway runs another
- **THEN** the session stops before the sandbox is touched and names the two and their fix

#### Scenario: The gateway does not say

- **WHEN** the gateway does not say which compute driver it runs
- **THEN** the session goes on
