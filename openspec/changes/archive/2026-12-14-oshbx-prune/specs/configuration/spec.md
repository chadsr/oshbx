## MODIFIED Requirements

### Requirement: Commands without an agent

`pull`, `push`, `stop`, `discard`, `prune`, `setup`, `ls` and `halt` SHALL run without an agent on.

#### Scenario: A stop with no agent

- **WHEN** `oshbx stop` runs and no agent is on
- **THEN** the stop runs
