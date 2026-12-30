# Spec Delta

## MODIFIED Requirements

### Requirement: The tools of a repository

The mise plugin SHALL hold `after_push mise $TARGET` in its `plugin.conf`.
When the repository has a mise config
(`mise.toml`, `.mise.toml`, `.mise/config.toml` or `.config/mise.toml`),
each push SHALL run `mise trust` in the sandbox, and nothing of the kind without one.
The first push into a sandbox SHALL run `mise install` too.
Each later push SHALL run it when the mise config or the lock file of the checkout changed since the last install in
that sandbox.
The files it compares SHALL be the four configs and `mise.lock`.
A failure SHALL be a warning: the session starts without the tools.

#### Scenario: A repository with a config

- **WHEN** the repository has a `mise.toml` and a push runs into a sandbox that never installed its tools
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: Nothing changed

- **WHEN** a push runs again into the same sandbox, and the configs and `mise.lock` are as they were at the last install
- **THEN** `mise trust` ran in the sandbox and `mise install` didn't

#### Scenario: A config changed

- **WHEN** `mise.toml` or `mise.lock` changed since the last install in the sandbox
- **THEN** `mise trust && mise install` ran in the sandbox

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaced the sandbox and a push runs
- **THEN** `mise trust && mise install` ran in the sandbox, since a new sandbox doesn't record an install

#### Scenario: No config

- **WHEN** the repository has no mise config
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** oshbx can't install the tools
- **THEN** oshbx warns, says to run `mise install` inside the sandbox, and the push goes on
