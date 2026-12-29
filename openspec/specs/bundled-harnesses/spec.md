# bundled-harnesses Specification

## Purpose

OpenCode, Claude Code and Codex are the harnesses bundled with oshbx: the plugins that run an agent in the sandbox.
This document covers what each brings into the sandbox, what it persists across sandboxes,
what it copies in from the host.
It also covers what it tells the agent about how work returns.
It also gives, for each, the directory where a plugin adds a rule.
The rule makes the harness ask the user before the agent runs a command.

## Requirements

### Requirement: Layout of a bundled harness

Each bundled harness SHALL be a directory of `plugins/` with `plugin.conf`, `sandbox.sh`, `image/`,
`network.yaml` and a `README.md`.
Its `plugin.conf` SHALL hold a `harness` line to register its command, and it SHALL have no `plugin.sh`.

#### Scenario: Both on

- **WHEN** `plugins/opencode`, `plugins/claude` and `plugins/codex` are on
- **THEN** `oshbx opencode` starts a session of OpenCode,
  `oshbx claude` one of Claude Code and `oshbx codex` one of Codex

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

`/etc/opencode/opencode.jsonc` SHALL name the instructions file, hold the permissions for reading what a push sends in,
and nothing that belongs to one user.
It SHALL deny nothing and ask before nothing.
The provider block and the MCP server SHALL appear in it as comments.
The self-updater of OpenCode SHALL be off: the binary isn't updated from inside the sandbox,
and an update belongs in a new layer.
`/etc/profile.d/opencode.sh` turns it off.

#### Scenario: No provider in the image

- **WHEN** someone reads the file in the image
- **THEN** it has no provider block and no MCP server.
  Each is there as a comment

#### Scenario: Each rule in it allows

- **WHEN** someone reads the file in the image
- **THEN** every rule in it allows

#### Scenario: A file sent in is readable

- **WHEN** someone reads the permissions of the file in the image
- **THEN** they allow reading `*.env` and `*.env.*`

#### Scenario: No update from inside

- **WHEN** someone reads `/etc/profile.d/opencode.sh` in the image
- **THEN** it turns off the self-updater of OpenCode

### Requirement: The endpoints of OpenCode

The `network.yaml` of the OpenCode harness SHALL hold the endpoints OpenCode itself needs,
and no endpoint of another plugin.

#### Scenario: In the assembled policy

- **WHEN** the harness is on
- **THEN** the assembled policy contains its entries under keys that start with `opencode_`

### Requirement: OpenCode persists its sessions

The OpenCode harness SHALL persist three directories that a replacement sandbox gets back from the copies oshbx saves:
`/sandbox/.local/share/opencode`, `/sandbox/.local/state/opencode` and `/sandbox/.opencode/plan`.
They hold the sessions and the prompt history of OpenCode, along with its plans.

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions, the history, and the plans of OpenCode are still there

### Requirement: What OpenCode removes

The `plugin.conf` of the OpenCode harness SHALL hold `clean opencode_clean`.
With it, in the place of `push_clean`, the OpenCode harness SHALL remove what the agent may have planted in the sandbox,
`/sandbox/.opencode/plan` excepted.
That covers plugins and configurations under `/sandbox/.config/opencode` and `/sandbox/.opencode`,
and an `opencode.json` or `opencode.jsonc` in its HOME.
It also covers `AGENTS.md` and `CLAUDE.md` at the root of its HOME, and `/sandbox/.claude`.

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
A change to `.gitignore` or `.gitattributes` comes back as a conflict.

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

`/etc/opencode/sandbox.AGENTS.md` SHALL tell the agent that there is no root and no sudo,
so it installs into user space.
That an HTTP 403 is the egress proxy,
so it gives the host and asks instead of trying other mirrors or disabling TLS verification.
And that API keys are placeholders, never printed, and never asked for.

#### Scenario: The refusals are there

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it states the lack of root, the meaning of a 403 and the status of keys as placeholders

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

### Requirement: Claude Code follows its documentation

The Claude Code harness SHALL follow the documentation of Claude Code in the way it installs its binary on each base.
Where it keeps its configuration and its state, and the endpoints it needs, SHALL follow it too.

#### Scenario: Its state persists

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions of Claude Code are still there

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

### Requirement: Codex follows its documentation

The Codex harness SHALL follow the documentation of Codex in the way it installs its binary on each base.
Where it keeps its configuration and its state, the variable it reads the key from, and the endpoints it needs,
SHALL follow it too.

#### Scenario: The key goes to the API

- **WHEN** a profile gives `OPENAI_API_KEY` in the sandbox and the agent runs `codex`
- **THEN** Codex sends the key as a Bearer token in the `authorization` header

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

### Requirement: A harness's README

Each bundled harness SHALL have a README that describes what it registers, what it persists,
what it copies in from the host, and what it removes.

#### Scenario: The README is there

- **WHEN** someone reads the `plugins/` directory
- **THEN** each harness in it has a `README.md` that covers them

### Requirement: The page of a harness names its saved state

The page of each bundled harness SHALL say where oshbx saves its state on the machine,
that a replacement sandbox gets it back.
It SHALL also say which command removes it.

#### Scenario: The page of a harness

- **WHEN** someone reads the page of a bundled harness
- **THEN** it says that oshbx saves the state of the harness on the machine, and that a replacement sandbox gets it back

### Requirement: The README of the Claude Code harness names its profile

The README of the Claude Code harness SHALL name the plugin that brings the profile of the harness.
It SHALL name the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Claude Code harness
- **THEN** it gives the `anthropic` plugin, `openshell/ANTHROPIC_API_KEY` and the `x-api-key` header

### Requirement: The README of the Codex harness gives its profile

The README of the Codex harness SHALL name the plugin that brings the profile of the harness.
It SHALL name the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Codex harness
- **THEN** it gives the `openai` plugin, `openshell/OPENAI_API_KEY` and the `authorization` header

### Requirement: Freedom inside the sandbox

The bundled configuration of each bundled harness SHALL turn off any sandbox of its own and SHALL deny nothing.
The fixed list of MCP servers is the exception: it denies the MCP servers that no plugin adds.
With that configuration alone, the agent SHALL edit, run and read without a question of permission.
Each README SHALL list what its harness still asks, which no setting removes.

#### Scenario: No sandbox of its own

- **WHEN** a bundled harness has a sandbox of its own
- **THEN** the bundled configuration turns it off

#### Scenario: It acts without asking

- **WHEN** a session starts with the bundled configuration of its harness and nothing else
- **THEN** the agent edits, runs and reads without a question of permission

#### Scenario: Each bundled rule allows

- **WHEN** someone reads the configuration oshbx bundles for a harness
- **THEN** every rule in it allows, apart from the fixed list of MCP servers

#### Scenario: The questions that remain

- **WHEN** someone reads the README of a harness
- **THEN** it lists each question the harness puts to the user, whatever oshbx configures

### Requirement: The temporary directory and the home directory are open in every harness

The agent SHALL edit, run and read under `/tmp` and under each other place the policy of the sandbox lets it write.
It SHALL read the files of its home directory too, in every bundled harness, without a question of permission.

#### Scenario: What the sandbox lets it write is open

- **WHEN** the agent edits, runs or reads under `/tmp`, or under another place the policy of the sandbox lets it write
- **THEN** no bundled harness asks and none denies

#### Scenario: The home directory is readable

- **WHEN** the agent reads a file in its home directory, outside the checkout
- **THEN** no bundled harness asks and none denies

### Requirement: Files a push sends in are readable

In each bundled harness, the agent SHALL read without asking, and without being denied,
whatever a push sends into the sandbox.
That covers a file named with `--with`.

#### Scenario: A file sent with the with flag

- **WHEN** a push sends a `.env` file in with `--with` and the agent reads it
- **THEN** no harness asks and none denies

### Requirement: The bundled configuration stands over the configuration of the user

The bundled configuration of each bundled harness SHALL be under `/etc`, belong to root,
and apply over the configuration a push copies in from the host.
The configuration of the host SHALL add to the bundled one and SHALL NOT replace it.

#### Scenario: It belongs to root

- **WHEN** oshbx builds the chain
- **THEN** each file of the bundled configuration of a harness is under `/etc` and belongs to root

#### Scenario: The place a harness reads over the configuration of a user

- **WHEN** someone reads the layer of a harness
- **THEN** its bundled configuration goes where its harness reads it over the configuration of a user

#### Scenario: The configuration of the host still adds

- **WHEN** the configuration of the host sets a value that the bundled configuration leaves alone
- **THEN** the agent applies it in the sandbox

### Requirement: A layer extends or overrides the bundled configuration

The README of each bundled harness SHALL give the place where a layer of the user adds configuration
that extends the bundled one.
It SHALL say how a later layer overrides the bundled one. oshbx SHALL put nothing of its own in that place.
To add an MCP server, a plugin adds a file to the directory of the fixed list.
It runs each script of the fixed list that the layers before it installed.
It never writes the file the harness reads.
Each README SHALL say how a plugin adds an MCP server.

#### Scenario: The place is empty

- **WHEN** oshbx builds the chain with `docker-mcp` off and no plugin of the user
- **THEN** nothing of oshbx is in the place a layer extends with

#### Scenario: The README gives both

- **WHEN** someone reads the README of a harness
- **THEN** it gives the place a layer extends with and how a later layer overrides,
  and it says how a plugin adds an MCP server

### Requirement: The settings oshbx may set

Apart from three kinds of setting, the bundled configuration SHALL leave each setting of a harness at its default.
One kind is the freedom of the agent.
Another is what the sandbox needs to work.
It covers the state directory of the harness and the instructions of oshbx, plus the key when the harness needs one.
The last is the pair for a pinned image, the self-updater off and the telemetry off, for each bundled harness.
Each README SHALL say what fails without each setting oshbx sets.

#### Scenario: Nothing else is set

- **WHEN** someone lists the settings of the bundled configuration of a harness
- **THEN** each is of one of the three kinds, or it is the fixed list of MCP servers

#### Scenario: The pair is everywhere

- **WHEN** someone reads the bundled configuration of each harness
- **THEN** each turns off its self-updater and its telemetry

#### Scenario: Each setting has its reason

- **WHEN** someone reads the README of a harness
- **THEN** it says what fails without each setting oshbx sets

### Requirement: The fixed list of MCP servers

The plugin of each bundled harness SHALL hold a script that writes the fixed list of MCP servers.
The list comes from the files of a directory of its own under `/etc`.
The file name is the server's name.
The layer of the harness SHALL run it.
For Claude Code the directory is `/etc/claude-code/mcp` and the file is `/etc/claude-code/managed-mcp.json`.
For OpenCode it is `/etc/opencode/mcp` and `/etc/opencode/opencode.json`.
For Codex it is `/etc/codex/mcp` and `/etc/codex/requirements.toml`.

#### Scenario: The list is empty

- **WHEN** oshbx builds the chain with no plugin that adds an MCP server
- **THEN** the file of the list is in each bundled harness, belongs to root and is empty

#### Scenario: Two plugins compose the list

- **WHEN** two plugins add an MCP server each
- **THEN** the list of each bundled harness defines both

#### Scenario: A later plugin replaces a server

- **WHEN** two plugins add a server with the same file name
- **THEN** the list has that server with the definition of the plugin that sorts later by name

### Requirement: The fixed list of MCP servers in Codex

The script of Codex SHALL read the `*.toml` files of `/etc/codex/mcp`.
It SHALL add the table of each server to `/etc/codex/managed_config.toml`,
and its `identity` to `/etc/codex/requirements.toml`: the URL of the server, or its command for stdio.
Both go after what the layer wrote there and in the place of what an earlier run wrote.
With no server, `requirements.toml` SHALL hold `[mcp_servers]` alone.
The layer SHALL run the script after it writes `requirements.toml`.

#### Scenario: The list is empty

- **WHEN** oshbx builds the layer of Codex with no plugin that adds an MCP server
- **THEN** `requirements.toml` has `[mcp_servers]` alone, and `managed_config.toml` has no table of a server

#### Scenario: Two plugins compose the list

- **WHEN** two plugins add an MCP server each
- **THEN** `managed_config.toml` has the table of each and `requirements.toml` the `identity` of each

#### Scenario: A later plugin replaces a server

- **WHEN** two plugins add a server with the same file name
- **THEN** the table and the `identity` have the URL of the plugin that sorts later by name

#### Scenario: A server of stdio

- **WHEN** a fragment has a `command` and no URL
- **THEN** `managed_config.toml` has its table and `requirements.toml` its `identity` with the command

#### Scenario: The script runs again

- **WHEN** the script runs again with the same files
- **THEN** the two files are what they were after the first run

### Requirement: MCP servers come from the list alone

Each bundled harness SHALL load an MCP server from its fixed list alone, whatever the agent writes in the sandbox.
The configuration of the host is no exception: its MCP servers go through a plugin.
For OpenCode the list has a policy that denies every MCP server but those in it.
That policy is the only rule that oshbx denies with.
The list is the one setting of a harness apart from the three kinds of `The settings oshbx may set`.

#### Scenario: The agent can't add a server

- **WHEN** the agent writes a definition of an MCP server in a file of its own, and lists the servers of its harness
- **THEN** that server isn't in the list, and each server of the fixed list is

### Requirement: The ask rules a plugin adds

Each bundled harness SHALL have a directory of its own under `/etc` where a plugin adds a rule
that makes the harness ask the user.
The harness asks before the agent runs a command.
The directory SHALL have one file for each plugin, named after the plugin.
A plugin that sorts later by name SHALL replace the file of an earlier one. oshbx SHALL put nothing of its own in
that directory.

#### Scenario: The place is empty

- **WHEN** oshbx builds the chain with no plugin that adds an ask rule
- **THEN** no file of a plugin is in that directory of a harness that is on,
  and the harness asks before no command on account of a plugin

#### Scenario: Two plugins add a rule each

- **WHEN** two plugins that are on add an ask rule each
- **THEN** each bundled harness that is on has a file of each, and asks before both commands

#### Scenario: A later plugin replaces a rule

- **WHEN** two plugins add a file of the same name
- **THEN** each bundled harness that is on has the file of the plugin that sorts later by name,
  and asks before the commands of that file alone

### Requirement: The ask rules in Claude Code

For Claude Code the directory SHALL be `/etc/claude-code/managed-settings.d/`,
and a file in it SHALL hold its rules under `permissions.ask`.
Claude Code merges each file after `managed-settings.json`.
A rule asks in `bypassPermissions`, and an `allow` in the settings of the host or of a project doesn't lift it.

#### Scenario: A rule asks in bypass mode

- **WHEN** a plugin adds a file with a rule under `permissions.ask`,
  and a session starts with the bundled configuration of Claude Code
- **THEN** Claude Code asks the user before the agent runs the command the rule names

#### Scenario: An allow doesn't lift it

- **WHEN** the settings of the host or of a project allow a command that a rule names
- **THEN** Claude Code still asks the user

### Requirement: The ask rules in Codex

For Codex the directory SHALL be `/etc/codex/ask`, and a file in it SHALL hold tables `[[rules.prefix_rules]]` alone.
The script of the fixed list SHALL write the tables of each file into `/etc/codex/requirements.toml`,
after the identities of the fixed list.
A rule SHALL have a `pattern` of tokens and the decision `prompt-user`.
A rule of the host or of a project SHALL NOT override it, and an approval of a session SHALL NOT satisfy it.
The build SHALL stop when a file holds another table.

#### Scenario: A rule is a rule of the requirements

- **WHEN** a plugin adds a file with a rule and the script of Codex runs
- **THEN** `requirements.toml` holds the rule after the identities of the fixed list

#### Scenario: A file holds another table

- **WHEN** a file of `/etc/codex/ask` holds a table other than `[[rules.prefix_rules]]` and the script of Codex runs
- **THEN** the build stops and names the file

#### Scenario: The script runs again

- **WHEN** the script of Codex runs again with the same files
- **THEN** `requirements.toml` is what it was after the first run

#### Scenario: The build reads the file back

- **WHEN** the layer of a plugin that adds a rule is built on the layer of Codex
- **THEN** Codex reads `requirements.toml` with the tables of the plugin at the build, and the build stops when it can't

#### Scenario: A rule asks under full access

- **WHEN** a plugin adds a file with a rule of `prompt-user`,
  and a session starts with the bundled configuration of Codex
- **THEN** Codex asks the user before the agent runs the command the rule names

#### Scenario: A project can't lift a rule

- **WHEN** the configuration of the host or of a project allows a command that a rule names
- **THEN** Codex still asks the user

### Requirement: The ask rules in OpenCode

For OpenCode the directory SHALL be `/etc/opencode/ask`, and a file in it SHALL hold an array of statements of policy.
The script of the fixed list SHALL write the statements of each file into the `policies` of
`/etc/opencode/opencode.json`, after those of the fixed list.
A statement with `deny` SHALL make OpenCode ask the user each time the agent runs the command it names.
The configuration of the host or of a project SHALL NOT lift it.
The build SHALL stop when a file isn't a JSON array.

#### Scenario: A rule is a statement of policy

- **WHEN** a plugin adds a file with a statement and the script of OpenCode runs
- **THEN** the `policies` of `opencode.json` end with that statement

#### Scenario: A file that isn't an array

- **WHEN** a file of `/etc/opencode/ask` isn't a JSON array and the script of OpenCode runs
- **THEN** the build stops and names the file

#### Scenario: The script runs again

- **WHEN** the script of OpenCode runs again with the same files
- **THEN** `opencode.json` is what it was after the first run

#### Scenario: A project can't lift a rule

- **WHEN** the configuration of the host or of a project allows a command that a statement names
- **THEN** OpenCode still asks the user

### Requirement: The README of a harness says how a plugin adds an ask rule

The README of each bundled harness SHALL say how a plugin adds a rule that asks before a command.
It SHALL name the directory of that harness, and the form of the rule in it.

#### Scenario: The README gives the place

- **WHEN** someone reads the README of a harness
- **THEN** it says how a plugin adds a rule that asks, and names the directory and the form of the rule for that harness

### Requirement: What a bundled harness declares

The `plugin.conf` of `claude` SHALL hold `clean claude_clean`,
a `copy` line that brings the configuration of the host in, and `check_image claude`.
The `plugin.conf` of `codex` SHALL hold `clean codex_clean`, such a `copy` line,
`after_push codex_trust $TARGET` and `check_image codex`.
The `after_push` hook marks the checkout trusted, and when it can't,
it says that Codex will ask at each session whether to trust the directory.
The message says how to trust it by hand.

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
  It also includes how to trust it by hand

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
It SHALL say that a file to show goes into the checkout, at a path git doesn't ignore.
It SHALL leave the directory of a plugin to the `instruct` lines of that plugin.
The directory of a plugin that is off isn't there.

#### Scenario: The user is on the host

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** it says that the user is on the host and that the checkout is all they read.
  It says that a file to show goes into the checkout at a path git doesn't ignore

#### Scenario: The directory of a plugin

- **WHEN** someone reads `/etc/opencode/sandbox.AGENTS.md` in the image
- **THEN** `/mnt/mcp-downloads` isn't in it
