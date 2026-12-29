# Spec Delta

## ADDED Requirements

### Requirement: The page of a harness names its saved state

The page of each bundled harness SHALL say where oshbx saves its state on the machine.
It SHALL say that a replacement sandbox gets it back, and which command removes it.

#### Scenario: The page of a harness

- **WHEN** someone reads the page of a bundled harness
- **THEN** it says that oshbx saves the state of the harness on the machine, and that a replacement sandbox gets it back

## MODIFIED Requirements

### Requirement: OpenCode persists its sessions

The OpenCode harness SHALL persist three directories that a replacement sandbox gets back from the copies oshbx saves:
`/sandbox/.local/share/opencode`, `/sandbox/.local/state/opencode` and `/sandbox/.opencode/plan`.
They hold the sessions and the prompt history of OpenCode, along with its plans.

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions, the history, and the plans of OpenCode are still there

### Requirement: The Claude Code harness

The Claude Code harness SHALL follow the same layout: the `claude` binary and its configuration under `/etc`,
owned by root, with `/etc/profile.d/claude.sh` holding `CLAUDE_CONFIG_DIR` `readonly`.
Its state SHALL be in directories that oshbx saves, and that a replacement sandbox gets back,
and its endpoints in `network.yaml`.
A `push_clean` SHALL remove what it may have planted, a `push_post` SHALL copy the configuration of the host in,
and an `image_built` SHALL run `claude --version`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image
- **THEN** `claude --version` runs in it with no network

#### Scenario: The host's configuration

- **WHEN** the host has a Claude Code configuration
- **THEN** it's in the sandbox after a push

### Requirement: The Codex harness

The Codex harness SHALL follow the same layout: the `codex` command and its configuration under `/etc/codex`,
owned by root, with `/etc/profile.d/codex.sh` holding `CODEX_HOME` `readonly`.
Its state SHALL be in a directory that oshbx saves for the next sandbox, and its endpoints in `network.yaml`.
A `push_clean` SHALL remove what it may have planted.
A `push_post` SHALL copy the configuration of the host in and mark the checkout trusted,
and an `image_built` SHALL run `codex --version`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image
- **THEN** `codex --version` runs in it with no network

#### Scenario: The host's configuration

- **WHEN** the host has a Codex configuration
- **THEN** `config.toml`, `AGENTS.md` and `skills` are in the sandbox after a push, and `auth.json` is not

#### Scenario: The checkout is trusted

- **WHEN** a push ran
- **THEN** `config.toml` in the sandbox marks the checkout as trusted

#### Scenario: Its state persists

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions of Codex are still there
