# Spec Delta

## MODIFIED Requirements

### Requirement: Ignored paths aren't pulled

A pull SHALL NOT write a path the host ignores, and oshbx SHALL list it as `not pulled (ignored here)`.
The rules of a submodule, or of a repository of its own, apply to a path under it.
A path the sandbox committed arrives, tracked, ignored on the host, or not.
A path a push sent is ignored in the sandbox too, so a pull SHALL bring nothing of it back and SHALL NOT list it.

#### Scenario: Added and ignored

- **WHEN** the agent added a file whose name the host ignores
- **THEN** the file is listed and not pulled, and the rest of the pull goes through

#### Scenario: A submodule is there

- **WHEN** the agent added a file the host ignores
- **AND** the host's checkout contains a submodule whose name starts with the name of that file's directory
- **THEN** the file is listed and not pulled, and the rest of the pull goes through

#### Scenario: Committed in the sandbox

- **WHEN** the agent committed a file whose name the host ignores
- **THEN** the file arrives with the commit, tracked

#### Scenario: The host has a file of that name

- **WHEN** the host has an ignored file and the sandbox added a file of that name
- **THEN** the file of the host stays as it's

#### Scenario: A path a push sent

- **WHEN** a push sent an ignored path and the agent edited it in the sandbox
- **THEN** the pull brings nothing of the edit back, lists nothing of the path, and the file of the host stays as it's
