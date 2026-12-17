# Spec Delta

## MODIFIED Requirements

### Requirement: The fix of each failure

A failed link SHALL print `FAIL NAME: REMEDY`, with the remedy that fixes it.
The remedy of the gateway SHALL name how to ask for its service on Linux and on macOS.

#### Scenario: Links missing

- **WHEN** Docker isn't running and a profile has no provider
- **THEN** oshbx prints a line for each with its fix, and the exit status is 1

#### Scenario: The gateway doesn't answer

- **WHEN** the gateway doesn't answer
- **THEN** the remedy gives the service of systemd and the one of Homebrew
