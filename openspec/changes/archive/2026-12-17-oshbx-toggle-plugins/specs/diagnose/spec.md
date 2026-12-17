# Spec Delta

## MODIFIED Requirements

### Requirement: No agent on

With no agent on, `oshbx diagnose` SHALL report a failure and say to run `oshbx plugins enable <agent>`.

#### Scenario: None on

- **WHEN** `oshbx diagnose` runs and no agent is on
- **THEN** its output has the failure and the command `oshbx plugins enable <agent>`, and its exit status is 1
