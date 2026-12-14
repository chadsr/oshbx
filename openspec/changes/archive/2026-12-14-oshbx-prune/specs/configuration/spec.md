## MODIFIED Requirements

### Requirement: Commands that need no agent

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run with no agent on.

#### Scenario: A stop with no agent

- **WHEN** `oshbx stop` runs and no agent is on
- **THEN** the stop runs
