# Spec Delta

## ADDED Requirements

### Requirement: The mount of docker-mcp

The `docker-mcp` plugin SHALL mount the volume `docker-mcp-downloads` at `/mnt/mcp-downloads` of the sandbox, read-only.

#### Scenario: The mount

- **WHEN** oshbx creates a sandbox with the plugin on
- **THEN** `/mnt/mcp-downloads` of the sandbox is the volume `docker-mcp-downloads`, mounted read-only

#### Scenario: The instruction line

- **WHEN** someone reads the README of the plugin
- **THEN** it gives a line for the instruction file of the harness
  that says to save the files of an MCP tool under `/mnt/mcp-downloads`

### Requirement: The gateway check of docker-mcp

The `diagnose` hook of the `docker-mcp` plugin SHALL check that the Docker MCP Gateway answers on port 8811 of the host.
It SHALL print `ok` for it or `FAIL` with a remedy, and mark the failure.

#### Scenario: The gateway is down

- **WHEN** `oshbx diagnose` runs and nothing answers at `http://127.0.0.1:8811/health`
- **THEN** its output has `FAIL  Docker MCP gateway:` and a remedy, and its exit status is 1

#### Scenario: The gateway is up

- **WHEN** `oshbx diagnose` runs and the gateway answers there
- **THEN** its output has `ok    Docker MCP gateway`, and this check isn't what makes it fail

### Requirement: The layer of docker-mcp

The `docker-mcp` plugin SHALL hold an `image/Dockerfile` that adds the definition of one MCP server, `MCP_GATEWAY`,
to the fixed list of each bundled harness: `/etc/opencode/mcp/MCP_GATEWAY.json`,
`/etc/claude-code/mcp/MCP_GATEWAY.json` and `/etc/codex/mcp/MCP_GATEWAY.toml`.
The layer SHALL run each script of the fixed list that the layers before it installed.
It SHALL write nothing else, and never a file that a harness reads its MCP servers from.

#### Scenario: The server in OpenCode

- **WHEN** someone reads `/etc/opencode/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it defines `MCP_GATEWAY` at `http://host.openshell.internal:8811/mcp`, of the type `remote`,
  with the header `Authorization: Bearer {env:MCP_GATEWAY_AUTH_TOKEN}` and no OAuth

#### Scenario: The server in Claude Code

- **WHEN** someone reads `/etc/claude-code/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it defines `MCP_GATEWAY` at `http://host.openshell.internal:8811/mcp`, of the type `http`,
  with the header `Authorization: Bearer ${MCP_GATEWAY_AUTH_TOKEN}`

#### Scenario: The server in Codex

- **WHEN** someone reads `/etc/codex/mcp/MCP_GATEWAY.toml` of the final image
- **THEN** it has `url = "http://host.openshell.internal:8811/mcp"`
  and `bearer_token_env_var = "MCP_GATEWAY_AUTH_TOKEN"`

#### Scenario: No other file changes

- **WHEN** someone reads `plugins/docker-mcp/image/Dockerfile`
- **THEN** it copies its three files into the directories of the fixed list alone and runs the scripts.
  Files of a harness and of the sandbox instructions are left as they are.

#### Scenario: A server of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it says that each harness loads its MCP servers from the fixed list alone,
  and shows how a plugin of the user adds one

### Requirement: The profile of the Docker MCP Gateway comes with the plugin

The `docker-mcp` plugin SHALL hold a `profile.yaml` with the id `mcp-gateway` that gives `/usr/local/bin/claude`,
`/usr/local/bin/opencode` and `/usr/local/bin/codex` the variable `MCP_GATEWAY_AUTH_TOKEN` as `auth_style: bearer`
for the `authorization` header, at `host.openshell.internal` on port 8811.
The credential SHALL be `required: false`.
It SHALL list the variable in `env_vars` and SHALL NOT contain its value.
With the plugin off, oshbx SHALL NOT give a sandbox a provider of the gateway.

#### Scenario: The plugin is on

- **WHEN** `oshbx setup` runs with the plugin on and OpenShell doesn't know the profile
- **THEN** it lints and imports the profile, and it creates the provider `mcp-gateway`

#### Scenario: The plugin is off

- **WHEN** the plugin is off
- **THEN** `oshbx setup` asks OpenShell nothing about the profile,
  and oshbx creates every sandbox without a provider of the gateway

#### Scenario: The plugin turned off after a setup

- **WHEN** the plugin was on at the last `oshbx setup`, is off now and another profile is on, and `oshbx` runs
- **THEN** the session stops and says to run `oshbx setup`,
  and the sandbox oshbx makes after that doesn't get a provider of the gateway

#### Scenario: The profile matches the binaries

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it declares `MCP_GATEWAY_AUTH_TOKEN` as `auth_style: bearer` for the `authorization` header,
  with `required: false`, `host.openshell.internal` on port 8811 for `/usr/local/bin/claude`,
  `/usr/local/bin/opencode` and `/usr/local/bin/codex`, and the file has no value of the token

#### Scenario: With and without a token

- **WHEN** someone reads the README of the plugin
- **THEN** it gives the variable `MCP_GATEWAY_AUTH_TOKEN` and says where the credential plugins keep it
- **AND** it says that the gateway runs without auth when no plugin has the value

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/docker-mcp`
- **THEN** it has `image/Dockerfile`, `image/MCP_GATEWAY.claude.json`, `image/MCP_GATEWAY.codex.toml`,
  `image/MCP_GATEWAY.opencode.json`, `profile.yaml`, `plugin.sh` and `README.md` alone

### Requirement: The gateway allows every tool

The endpoint of the profile SHALL allow every core MCP method: `allow_all_known_mcp_methods: true`,
and the revisions `2025-03-26`, `2025-06-18`, `2025-11-25` and `2026-07-28`.
The profile SHALL have no `rules` and no `deny_rules`.

#### Scenario: Any tool

- **WHEN** a harness that the profile lists calls a tool of the gateway
- **THEN** OpenShell lets the call through, whatever the name of the tool

#### Scenario: Any revision

- **WHEN** such a harness sends a request in one of the four revisions, or with no revision in the header
- **THEN** OpenShell accepts the revision of the request

#### Scenario: No rule

- **WHEN** someone reads `plugins/docker-mcp/profile.yaml`
- **THEN** it has no `rules` and no `deny_rules`

#### Scenario: An allowlist of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it shows how to copy the plugin into the plugins directory of the oshbx config.
  It also shows how to add a `rules` entry with `tool: any`, which lets the calls of those tools through alone
