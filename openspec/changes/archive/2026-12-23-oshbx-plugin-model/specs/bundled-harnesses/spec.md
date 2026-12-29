# Spec Delta

## ADDED Requirements

### Requirement: What a bundled harness declares

The `plugin.conf` of `claude` SHALL hold `clean claude_clean`,
a `copy` line that brings the configuration of the host in, and `check_image claude`.
The `plugin.conf` of `codex` SHALL hold `clean codex_clean`, such a `copy` line,
`after_push codex_trust $TARGET` and `check_image codex`.
The `after_push` line marks the checkout trusted.
When it can't, it says that Codex will ask at each session whether to trust the directory and how to trust it by hand.

#### Scenario: The lines of claude

- **WHEN** someone reads `plugins/claude/plugin.conf`
- **THEN** it holds `clean claude_clean`, a `copy` line and `check_image claude`

#### Scenario: The lines of codex

- **WHEN** someone reads `plugins/codex/plugin.conf`
- **THEN** it holds `clean codex_clean`, a `copy` line, `after_push codex_trust $TARGET` and `check_image codex`

#### Scenario: A checkout it can't trust

- **WHEN** `oshbx_codex_trust` fails in the sandbox
- **THEN** the warning of the failed `after_push` includes what the sandbox said:
  that Codex will ask at each session whether to trust the directory.
  The warning also says how to trust it by hand

### Requirement: The instructions reach the agent

The layer of each bundled harness SHALL deliver `oshbx-instructions.md` to its agent, after the text of oshbx.
OpenCode SHALL list `/etc/opencode/oshbx-instructions.md` in the `instructions` of its configuration,
Claude Code SHALL have it at the end of `/etc/claude-code/CLAUDE.md`,
and Codex at the end of the text of `/etc/codex/requirements.toml`.

#### Scenario: A line in the image of OpenCode

- **WHEN** `docker-mcp` and `opencode` are on and oshbx builds the final image
- **THEN** `/etc/opencode/oshbx-instructions.md` holds the heading `docker-mcp` and its lines,
  and `opencode.jsonc` lists the file after `sandbox.AGENTS.md`

#### Scenario: A line in the image of Claude Code

- **WHEN** `docker-mcp` and `claude` are on and oshbx builds the final image
- **THEN** `/etc/claude-code/CLAUDE.md` holds the text of oshbx, then the heading `docker-mcp` and its lines

#### Scenario: A line in the image of Codex

- **WHEN** `docker-mcp` and `codex` are on and oshbx builds the final image
- **THEN** `/etc/codex/requirements.toml` holds the text of oshbx, then the heading `docker-mcp` and its lines

#### Scenario: No line

- **WHEN** no plugin that is on has an `instruct` line and oshbx builds the final image of a harness
- **THEN** what the agent gets is the text of oshbx alone

### Requirement: Instructions on what the user sees

`/etc/opencode/sandbox.AGENTS.md` SHALL say that the user is on the host and that the checkout is all they read.
That way the agent points them at the checkout alone when it wants a file seen.
It SHALL also say that a file to show goes into the checkout, at a path git doesn't ignore.
It SHALL leave the directory of a plugin to the `instruct` lines of that plugin,
because the directory of a plugin that is off isn't there.

#### Scenario: The user is on the host

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it says that the user is on the host and that the checkout is all they read.
  It also says that a file to show goes into the checkout at a path git doesn't ignore

#### Scenario: The directory of a plugin

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** `/mnt/mcp-downloads` isn't in it

## MODIFIED Requirements

### Requirement: Layout of a bundled harness

Each bundled harness SHALL be a directory of `plugins/` with `plugin.conf`, `sandbox.sh`, `image/`,
`network.yaml` and a `README.md`.
Its `plugin.conf` SHALL hold a `harness` line to register its command, and it SHALL have no `plugin.sh`.

#### Scenario: Both on

- **WHEN** `plugins/opencode`, `plugins/claude` and `plugins/codex` are on
- **THEN** `oshbx opencode` starts a session of OpenCode,
  `oshbx claude` one of Claude Code and `oshbx codex` one of Codex

### Requirement: What OpenCode removes

The `plugin.conf` of the OpenCode harness SHALL hold `clean opencode_clean`.
With it, in the place of `push_clean`, the OpenCode harness SHALL remove what the agent may have planted in the sandbox,
`/sandbox/.opencode/plan` excepted.
That covers plugins and configurations under `/sandbox/.config/opencode` and `/sandbox/.opencode`,
an `opencode.json` or `opencode.jsonc` in its HOME, `AGENTS.md` and `CLAUDE.md` at the root of its HOME,
and `/sandbox/.claude`.

#### Scenario: Planted before the push

- **WHEN** the agent planted a configuration file in its HOME and a push runs
- **THEN** both no longer exist when the agent starts

#### Scenario: The plans stay

- **WHEN** a plan is in `/sandbox/.opencode/plan` and a push runs
- **THEN** the plan is still there when the agent starts

### Requirement: What OpenCode copies in

The `plugin.conf` of the OpenCode harness SHALL hold a `copy` line of the host's
`${XDG_CONFIG_HOME:-$HOME/.config}/opencode` for `/sandbox/.config/opencode` with these entries: `AGENTS.md`, `agents`,
`cli.json`, `commands`, `dcp.jsonc` and `opencode.jsonc`.
In the place of `push_post`, oshbx SHALL copy each of them that exists into `/sandbox/.config/opencode`,
following links.

#### Scenario: The host's configuration

- **WHEN** the host's OpenCode configuration holds `AGENTS.md` and `opencode.jsonc`
- **THEN** both are in the sandbox after the push

### Requirement: OpenCode checks its image

The `plugin.conf` of the OpenCode harness SHALL hold `check_image opencode`,
which makes oshbx run `opencode --version` in the final image with no network.

#### Scenario: The check

- **WHEN** oshbx builds the final image
- **THEN** `opencode --version` ran in it, with no network

### Requirement: The Claude Code harness

The Claude Code harness SHALL follow the same layout.
The `claude` binary and its configuration are under `/etc`, owned by root,
and `/etc/profile.d/claude.sh` holds `CLAUDE_CONFIG_DIR` `readonly`.
The state of that harness SHALL be in directories that oshbx saves, and that a replacement sandbox gets back,
and its endpoints in `network.yaml`.
Its `plugin.conf` SHALL declare what a push does for it, as "What a bundled harness declares" says.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image
- **THEN** `claude --version` runs in it with no network

#### Scenario: The host's configuration

- **WHEN** the host has a Claude Code configuration
- **THEN** it's in the sandbox after a push

### Requirement: The Codex harness

The Codex harness SHALL follow the same layout.
The `codex` command and its configuration are under `/etc/codex`, owned by root,
and `/etc/profile.d/codex.sh` holds `CODEX_HOME` `readonly`.
The state of that harness SHALL be in a directory that oshbx saves for the next sandbox,
and its endpoints in `network.yaml`.
Its `plugin.conf` SHALL declare what a push does for it, as "What a bundled harness declares" says.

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
