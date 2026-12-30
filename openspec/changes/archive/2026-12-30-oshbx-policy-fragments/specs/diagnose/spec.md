# diagnose Specification (Delta)

## ADDED Requirements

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
