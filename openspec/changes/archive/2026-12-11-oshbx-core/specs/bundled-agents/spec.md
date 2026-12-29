# bundled-agents Specification (Delta)

## Purpose

OpenCode and Claude Code are the agents bundled with oshbx.
This document covers what each brings into the sandbox,
what it persists across sandboxes and what it copies in from the host.
It also covers what each tells the agent about how work returns.

## ADDED Requirements

### Requirement: Layout of a bundled agent

Each bundled agent SHALL be a directory with `plugin.sh`, `image/`, `network.yaml` and a `README.md`.
Its `plugin.sh` SHALL register its command with `oshbx_agent`.

#### Scenario: Both on

- **WHEN** `agents/opencode` and `agents/claude` are on
- **THEN** `oshbx opencode` starts a session of OpenCode and `oshbx claude` one of Claude Code

### Requirement: The OpenCode layer

The layer of the OpenCode agent SHALL add the `opencode` binary, copied from an upstream image pinned by digest,
and `/etc/opencode/` with `opencode.jsonc` and `sandbox.AGENTS.md`.
It SHALL NOT merge configuration of the host or install a plugin package or a toolchain.

#### Scenario: The binary runs

- **WHEN** oshbx builds the layer
- **THEN** `opencode --version` runs in the image with no network

#### Scenario: Root-owned configuration

- **WHEN** oshbx builds the layer
- **THEN** root owns `/etc/opencode`, and the agent's user can't change it

### Requirement: The sandbox configuration of OpenCode

`/etc/opencode/opencode.jsonc` SHALL name the instructions file, hold the permissions and the MCP policies,
and nothing that belongs to one user.
The provider block and the MCP server SHALL appear in it as comments.

#### Scenario: No provider in the image

- **WHEN** someone reads the file in the image
- **THEN** it has no provider block and no MCP server.
  Each is there as a comment

### Requirement: The endpoints of OpenCode

The `network.yaml` of the OpenCode agent SHALL hold the endpoints OpenCode itself needs, and no endpoint of a plugin.

#### Scenario: In the assembled policy

- **WHEN** the agent is on
- **THEN** the assembled policy contains its entries under keys that start with `opencode_`

### Requirement: OpenCode persists its sessions

The OpenCode agent SHALL persist two volumes that a replacement sandbox mounts again:
`<sandbox>-data` at `/sandbox/.local/share/opencode` and `<sandbox>-state` at `/sandbox/.local/state/opencode`.
They hold its sessions and its prompt history.

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions and the history of OpenCode are still there

### Requirement: What OpenCode removes

In `push_clean` the OpenCode agent SHALL remove what the agent may have planted in the sandbox.
That covers plugins and configurations under `/sandbox/.config/opencode` and `/sandbox/.opencode`.
It also covers an `opencode.json` or `opencode.jsonc` in HOME, `AGENTS.md` and `CLAUDE.md` at the root of HOME,
and `/sandbox/.claude`.

#### Scenario: Planted before the push

- **WHEN** the agent planted a configuration file in its HOME and a push runs
- **THEN** both no longer exist when the agent starts

### Requirement: What OpenCode copies in

In `push_post` the OpenCode agent SHALL copy into `/sandbox/.config/opencode` each of these entries of the host's
`${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists, following links: `AGENTS.md`, `agents`, `cli.json`,
`commands`, `dcp.jsonc` and `opencode.jsonc`.

#### Scenario: The host's configuration

- **WHEN** the host's OpenCode configuration holds `AGENTS.md` and `opencode.jsonc`
- **THEN** both are in the sandbox after the push

### Requirement: OpenCode checks its image

In `image_built` the OpenCode agent SHALL run `opencode --version` in the final image with no network.

#### Scenario: The check

- **WHEN** oshbx builds the final image
- **THEN** `opencode --version` ran in it, with no network

### Requirement: Instructions on how work returns

`/etc/opencode/sandbox.AGENTS.md` SHALL tell the agent that work returns through a git merge:
it commits on the branch it started from, or leaves its edits uncommitted.

#### Scenario: The instruction is there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it says that work returns through a git merge,
  and to commit on the branch it started from or leave edits uncommitted

### Requirement: Instructions on what remains in the sandbox

`/etc/opencode/sandbox.AGENTS.md` SHALL tell the agent that it runs in a snapshot,
so that edits the user makes now and gitignored files are absent.
It SHALL also tell the agent that stashes and commits on a branch it switches away from stay in the sandbox.
Those instructions SHALL also say that a change to `.gitignore` or `.gitattributes` comes back as a conflict.

The instructions SHALL also say that the checkout, and every other directory oshbx syncs into, stays where it's.
That way the user gets the request for a rename or a move of the repository.

#### Scenario: The limits are there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it states the snapshot, the stashes and the branches that stay,
  the conflict on `.gitignore` and `.gitattributes`, and that the checkout can't move

### Requirement: Instructions on the limits of the agent

`/etc/opencode/sandbox.AGENTS.md` SHALL tell the agent that there is no root and no sudo,
so it installs into user space.
It SHALL also tell it that an HTTP 403 is the egress proxy.
The agent then gives the host and asks rather than trying other mirrors or disabling TLS verification.
Last, the file SHALL say that API keys are placeholders, never printed, and never asked for.

#### Scenario: The refusals are there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it states the lack of root, the meaning of a 403 and the status of keys as placeholders

### Requirement: The Claude Code agent

The Claude Code agent SHALL follow the same layout.
Under `/etc`, owned by root, go the `claude` binary and the configuration.
The state goes in volumes that a replacement sandbox mounts again, and the endpoints in `network.yaml`.
A `push_clean` SHALL remove what it may have planted and a `push_post` SHALL copy the configuration of the host in.
An `image_built` SHALL run `claude --version`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image
- **THEN** `claude --version` runs in it with no network

#### Scenario: The host's configuration

- **WHEN** the host has a Claude Code configuration
- **THEN** it's in the sandbox after a push

### Requirement: Claude Code follows its documentation

The Claude Code agent SHALL follow the documentation of Claude Code on how it installs its binary on each base.
The documentation also states where it keeps its configuration and state, and which endpoints it needs.

#### Scenario: Its state persists

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions of Claude Code are still there

### Requirement: Both agents run on the base

The binary of each bundled agent SHALL run on `alpine`, the base oshbx bundles.
A layer that can't provide it for a base SHALL fail the build naming that base.

#### Scenario: Alpine

- **WHEN** oshbx builds the chain on `alpine` with both agents on
- **THEN** `opencode --version` and `claude --version` run in the result

### Requirement: An agent's README

Each bundled agent SHALL have a README that describes what it registers, what it persists,
what it copies in from the host, and what it removes.

#### Scenario: The README is there

- **WHEN** someone reads the `agents/` directory
- **THEN** each agent in it has a `README.md` that covers them
