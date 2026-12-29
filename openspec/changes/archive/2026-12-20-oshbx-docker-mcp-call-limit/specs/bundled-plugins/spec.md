# Spec Delta

## ADDED Requirements

### Requirement: The limit of a call of docker-mcp

The definition of `MCP_GATEWAY` SHALL limit a call of a tool to 300 seconds in each bundled harness,
in the form of its harness.
That way a call ends when the gateway is down or stuck.
The README SHALL say the limit, and how a user sets another in a copy of the plugin.

#### Scenario: The limit in OpenCode

- **WHEN** someone reads `/etc/opencode/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it has `timeout` with `execution` set to `300000`, in milliseconds

#### Scenario: The limit in Claude Code

- **WHEN** someone reads `/etc/claude-code/mcp/MCP_GATEWAY.json` of the final image
- **THEN** it has `timeout` set to `300000`, in milliseconds

#### Scenario: The limit in Codex

- **WHEN** someone reads `/etc/codex/mcp/MCP_GATEWAY.toml` of the final image
- **THEN** it has `tool_timeout_sec = 300`

#### Scenario: One limit

- **WHEN** someone reads the three files
- **THEN** they name the same number of seconds

#### Scenario: A limit of their own

- **WHEN** someone reads the README of the plugin
- **THEN** it says that a call of a tool ends at the limit, and how to change the number in a copy of the plugin
