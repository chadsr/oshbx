# Proposal

## Why

A call of a tool of the Docker MCP Gateway can run without an end.
When the gateway is down or stuck, OpenCode waits up to 12 hours on a call.
Claude Code waits up to about 28 hours, while Codex waits up to 5 minutes.
The agent waits with it.
Each harness caps a call of a tool for each server, and the fragments of `MCP_GATEWAY` don't set that cap.

## What Changes

- Each fragment of `MCP_GATEWAY` limits a call of a tool to 300 seconds, in the form of its harness:
  - `MCP_GATEWAY.opencode.json` has `timeout.execution`, in milliseconds
  - `MCP_GATEWAY.claude.json` has `timeout`, in milliseconds
  - `MCP_GATEWAY.codex.toml` has `tool_timeout_sec`, in seconds
- A test compares the number of seconds in the three files.
- The README and the docs page of the plugin give the limit, and the way to set another in a copy of the plugin.
- **BREAKING** for a tool of the gateway that runs past 5 minutes:
  its call ends there with an error in OpenCode and in Claude Code.
  Codex ends it there already.
- Not here:
  - The limit of a connection at the start of a session.
    Each harness ends it after 30 seconds.
  - A limit for the servers of other plugins, which a plugin writes in the fragments of its own server.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-plugins`: adds `The limit of a call of docker-mcp`.
  Each fragment of `MCP_GATEWAY` limits a call of a tool to 300 seconds, in the form of its harness.

## Impact

- `plugins/docker-mcp/image/MCP_GATEWAY.*` gets one line more in each of its three files.
- `tests/bundled-plugins.bats` gets the tests of the five scenarios.
  Its test of `The server in Codex` compares the whole file, and its expected text gets the new line.
- `plugins/docker-mcp/README.md` and `docs/src/plugins/docker-mcp.md` get a section on the limit.
- The delta of `bundled-plugins` adds one requirement.
  `bundled-harnesses` doesn't change: the limit is part of a server in the fixed list, and no script of a list changes.
- `tests/image.sh` compares each fragment in the image with the file of its plugin, byte for byte.
  It covers the new line unchanged.
- The sources are OpenCode 2.6.4 (`packages/core/src/mcp/client.ts`) and Codex 0.179.0
  (`codex-rs/config/src/mcp_types.rs`, `codex-rs/codex-mcp/src/rmcp_client.rs`).
  Claude Code is from its docs alone, on its pages for MCP and for its variables.
