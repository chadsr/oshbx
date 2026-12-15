# Spec Delta

## MODIFIED Requirements

### Requirement: The sandbox is brought up to date

Before the push, a session SHALL check that the profiles are as `oshbx setup` left them,
that the command of the compute driver that is on is there, that the image is current, and that the sandbox exists,
runs, and matches its layout marker.

#### Scenario: A profile changed

- **WHEN** a profile changed or was added since the last `oshbx setup`
- **THEN** the session stops before the sandbox is touched and says to run `oshbx setup`

#### Scenario: No Docker

- **WHEN** the `docker` command is not found
- **THEN** the session stops and says `docker not found`

#### Scenario: No compute driver

- **WHEN** the command of another compute driver that is on is not found
- **THEN** the session stops and says `<compute driver> not found`
