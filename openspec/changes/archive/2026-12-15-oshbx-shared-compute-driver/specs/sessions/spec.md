# Spec Delta

## MODIFIED Requirements

### Requirement: Bringing the sandbox up to date

Before the push, a session SHALL check that the profiles are as `oshbx setup` left them,
that the gateway runs the compute driver of the plugin that is on, when the plugin declares one,
that the command of that compute driver is there, that the image is current, and that the sandbox exists, runs,
and matches its layout marker.

#### Scenario: A profile changed

- **WHEN** a profile changed since the last `oshbx setup`, or a new one exists
- **THEN** the session stops before it touches the sandbox and says to run `oshbx setup`

#### Scenario: No Docker

- **WHEN** the `docker` command isn't found
- **THEN** the session stops and says `docker not found`

#### Scenario: No compute driver

- **WHEN** the command of another compute driver that is on isn't found
- **THEN** the session stops and says `<compute driver> not found`

#### Scenario: Another compute driver on the gateway

- **WHEN** the plugin that is on declares a compute driver, and the gateway runs another
- **THEN** the session stops before it touches the sandbox and gives the two and their fix

#### Scenario: The gateway doesn't say

- **WHEN** the gateway doesn't say which compute driver it runs
- **THEN** the session goes on
