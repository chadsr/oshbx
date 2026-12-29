# bundled-harnesses Specification (Delta)

## Purpose

OpenCode and Claude Code are the harnesses bundled with oshbx: the plugins that run an agent in the sandbox.
This document covers what each brings into the sandbox and what it persists across sandboxes.
It also covers what each copies in from the host, and what it tells the agent about how work returns.

## ADDED Requirements

### Requirement: Layout of a bundled harness

Each bundled harness SHALL be a directory of `plugins/` with `plugin.sh`, `image/`, `network.yaml` and a `README.md`.
Its `plugin.sh` SHALL call `oshbx_harness` to register its command.

#### Scenario: Both on

- **WHEN** `plugins/opencode` and `plugins/claude` are on
- **THEN** `oshbx opencode` starts a session of OpenCode and `oshbx claude` one of Claude Code

### Requirement: The OpenCode layer

The layer of the OpenCode harness SHALL add the `opencode` binary, copied from an upstream image pinned by digest,
`/etc/opencode/` with `opencode.jsonc` and `sandbox.AGENTS.md`, and `/etc/profile.d/opencode.sh`,
which holds `OPENCODE_DISABLE_AUTOUPDATE=1` `readonly`.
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
It SHALL turn off the self-updater of OpenCode: the binary isn't updated from inside the sandbox,
and an update belongs in a new layer.

#### Scenario: No provider in the image

- **WHEN** someone reads the file in the image
- **THEN** it has no provider block and no MCP server.
  Each is there as a comment

#### Scenario: No update from inside

- **WHEN** someone reads the file in the image
- **THEN** it turns off the self-updater of OpenCode

### Requirement: The endpoints of OpenCode

The `network.yaml` of the OpenCode harness SHALL hold the endpoints OpenCode itself needs,
and no endpoint of another plugin.

#### Scenario: In the assembled policy

- **WHEN** the harness is on
- **THEN** the assembled policy contains its entries under keys that start with `opencode_`

### Requirement: OpenCode persists its sessions

The OpenCode harness SHALL persist three volumes that a replacement sandbox mounts again:
`<sandbox>-data` at `/sandbox/.local/share/opencode`,
`<sandbox>-state` at `/sandbox/.local/state/opencode` and `<sandbox>-plan` at `/sandbox/.opencode/plan`.
They hold the sessions and the prompt history of OpenCode, along with its plans.

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions, the history, and the plans of OpenCode are still there

### Requirement: What OpenCode removes

In `push_clean` the OpenCode harness SHALL remove what the agent may have planted in the sandbox,
`/sandbox/.opencode/plan` excepted.
That covers plugins and configurations under `/sandbox/.config/opencode` and `/sandbox/.opencode`.
It also covers an `opencode.json` or `opencode.jsonc` in its HOME.
Also covered are `AGENTS.md` and `CLAUDE.md` at the root of its HOME, and `/sandbox/.claude`.

#### Scenario: Planted before the push

- **WHEN** the agent planted a configuration file in its HOME and a push runs
- **THEN** both no longer exist when the agent starts

#### Scenario: The plans stay

- **WHEN** a plan is in `/sandbox/.opencode/plan` and a push runs
- **THEN** the plan is still there when the agent starts

### Requirement: What OpenCode copies in

In `push_post` the OpenCode harness SHALL copy into `/sandbox/.config/opencode` each of these entries of the host's
`${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists, following links: `AGENTS.md`, `agents`, `cli.json`,
`commands`, `dcp.jsonc` and `opencode.jsonc`.

#### Scenario: The host's configuration

- **WHEN** the host's OpenCode configuration holds `AGENTS.md` and `opencode.jsonc`
- **THEN** both are in the sandbox after the push

### Requirement: OpenCode checks its image

In `image_built` the OpenCode harness SHALL run `opencode --version` in the final image with no network.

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
A change to `.gitignore` or `.gitattributes` comes back as a conflict, and it says that too.

#### Scenario: The limits are there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it states the snapshot, the stashes and the branches that stay,
  and the conflict on `.gitignore` and `.gitattributes`

### Requirement: Instructions on the checkout that stays in place

`/etc/opencode/sandbox.AGENTS.md` SHALL say that the checkout, and every other directory oshbx syncs into,
stays where it's.
That way the user gets the request for a rename or a move of the repository.

#### Scenario: The checkout can't move

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it says that the checkout can't move, and that a rename or a move of the repository goes to the user

### Requirement: Instructions on the limits of the agent

`/etc/opencode/sandbox.AGENTS.md` SHALL tell the agent that there is no root and no sudo.
The agent installs into user space.
It SHALL also tell it that an HTTP 403 is the egress proxy.
The agent then gives the host and asks rather than trying other mirrors or disabling TLS verification.
Last, the file SHALL say that API keys are placeholders, never printed, and never asked for.

#### Scenario: The refusals are there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it states the lack of root, the meaning of a 403 and the status of keys as placeholders

### Requirement: The Claude Code harness

The Claude Code harness SHALL follow the same layout: the `claude` binary and its configuration under `/etc`,
owned by root, with `/etc/profile.d/claude.sh` holding `CLAUDE_CONFIG_DIR` `readonly`.
Its state SHALL be in volumes that a replacement sandbox mounts again, and its endpoints in `network.yaml`.
A `push_clean` SHALL remove what it may have planted, a `push_post` SHALL copy the configuration of the host in,
and an `image_built` SHALL run `claude --version`.

#### Scenario: The binary runs

- **WHEN** oshbx builds the final image
- **THEN** `claude --version` runs in it with no network

#### Scenario: The host's configuration

- **WHEN** the host has a Claude Code configuration
- **THEN** it's in the sandbox after a push

### Requirement: Claude Code follows its documentation

The Claude Code harness SHALL follow the documentation of Claude Code in the way it installs its binary on each base.
Where it keeps its configuration and its state, and the endpoints it needs, SHALL follow it too.

#### Scenario: Its state persists

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions of Claude Code are still there

### Requirement: Both harnesses run on the base

The binary of each bundled harness SHALL run on `alpine`, the base oshbx bundles, on x86_64 and on aarch64.
A layer that can't provide it for a base or an architecture SHALL fail the build naming that base.

#### Scenario: Alpine

- **WHEN** oshbx builds the chain on `alpine` with both harnesses on
- **THEN** `opencode --version` and `claude --version` run in the result

#### Scenario: Alpine on aarch64

- **WHEN** oshbx builds the chain on `alpine` with both harnesses on, on an aarch64 host
- **THEN** `opencode --version` and `claude --version` run in the result, and each is the binary of aarch64

### Requirement: A harness's README

Each bundled harness SHALL have a README that describes what it registers, what it persists,
what it copies in from the host, and what it removes.

#### Scenario: The README is there

- **WHEN** someone reads the `plugins/` directory
- **THEN** each harness in it has a `README.md` that covers them

### Requirement: The README of the Claude Code harness names its profile

The README of the Claude Code harness SHALL name the plugin that brings the profile of the harness.
It SHALL name the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Claude Code harness
- **THEN** it gives the `anthropic` plugin, `openshell/ANTHROPIC_API_KEY` and the `x-api-key` header
