# Spec Delta

## ADDED Requirements

### Requirement: The Codex harness

The Codex harness SHALL follow the same layout: the `codex` command and its configuration under `/etc/codex`,
owned by root, with `/etc/profile.d/codex.sh` holding `CODEX_HOME` `readonly`.
Its state SHALL be in a volume that a replacement sandbox mounts again, and its endpoints in `network.yaml`.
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

### Requirement: Codex follows its documentation

The Codex harness SHALL follow the documentation of Codex.
That covers how it installs its binary on each base.
It also covers where it keeps its configuration and its state, the variable it reads the key from,
and the endpoints it needs.

#### Scenario: The key goes to the API

- **WHEN** a profile gives `OPENAI_API_KEY` in the sandbox and the agent runs `codex`
- **THEN** Codex sends the key as a Bearer token in the `authorization` header

### Requirement: The README of the Codex harness gives its profile

The README of the Codex harness SHALL give the plugin that brings the profile of the harness.
It SHALL also give the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Codex harness
- **THEN** it gives the `openai` plugin, `openshell/OPENAI_API_KEY` and the `authorization` header

## MODIFIED Requirements

### Requirement: Layout of a bundled harness

Each bundled harness SHALL be a directory of `plugins/` with `plugin.sh`, `image/`, `network.yaml` and a `README.md`.
Its `plugin.sh` SHALL call `oshbx_harness` to register its command.

#### Scenario: Both on

- **WHEN** `plugins/opencode`, `plugins/claude` and `plugins/codex` are on
- **THEN** `oshbx opencode` starts a session of OpenCode,
  `oshbx claude` one of Claude Code and `oshbx codex` one of Codex

### Requirement: Both harnesses run on the base

The binary of each bundled harness SHALL run on `alpine`, the base oshbx bundles, on x86_64 and on aarch64.
A layer that can't provide it for a base or an architecture SHALL fail the build naming that base.

#### Scenario: Alpine

- **WHEN** oshbx builds the chain on `alpine` with every harness on
- **THEN** `opencode --version`, `claude --version` and `codex --version` run in the result

#### Scenario: Alpine on aarch64

- **WHEN** oshbx builds the chain on `alpine` with every harness on, on an aarch64 host
- **THEN** `opencode --version`, `claude --version` and `codex --version` run in the result,
  and each is the binary of aarch64
