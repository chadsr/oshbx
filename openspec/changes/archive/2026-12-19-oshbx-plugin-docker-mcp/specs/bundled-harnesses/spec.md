# Spec Delta

## ADDED Requirements

### Requirement: The fixed list of MCP servers

The plugin of each bundled harness SHALL come with a script.
It writes the fixed list of MCP servers from the files of a directory of its own under `/etc`.
The file name is the name of the server.
The layer of the harness SHALL run the script.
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

## MODIFIED Requirements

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

### Requirement: A layer extends or overrides the bundled configuration

The README of each bundled harness SHALL give the place where a layer of the user adds configuration
that extends the bundled one.
It SHALL also say how a later layer overrides the bundled one. oshbx SHALL put nothing of its own in that place.
To add an MCP server, a plugin adds a file to the directory of the fixed list.
It also runs each script of the fixed list that the layers before it installed.
It never writes the file the harness reads.
Each README SHALL say how a plugin adds an MCP server.

#### Scenario: The place is empty

- **WHEN** oshbx builds the chain with `docker-mcp` off and no plugin of the user
- **THEN** nothing of oshbx is in the place a layer extends with

#### Scenario: The README gives both

- **WHEN** someone reads the README of a harness
- **THEN** it gives the place a layer extends with and how a later layer overrides,
  and it says how a plugin adds an MCP server
