# Design

## Context

Motivation is in proposal.md.
Requirements are in `specs/bundled-plugins/spec.md`.

Constraints on the approach:

- **Each harness caps a call of a tool for each server.**

  | Harness | Field of a server | Unit | Default without it |
  | --- | --- | --- | --- |
  | OpenCode 2.6.4 | `timeout.execution` | ms | 12 hours |
  | Claude Code | `timeout` | ms | about 28 hours |
  | Codex 0.179.0 | `tool_timeout_sec` | s | 300 s |

- **OpenCode.**
  `packages/core/src/mcp/client.ts` reads `timeout` of a server with `startup`, `catalog` and `execution`,
  in milliseconds.
  `execution` ends a call of a tool, and progress from the server doesn't move it.

- **Claude Code.**
  Its docs give `timeout` of a server in milliseconds, and Claude Code ignores a value below 1000.
  An HTTP server has a limit of 60 seconds on each request, and the `timeout` of the server raises it past 60000.
  `managed-mcp.json` has the format of a `.mcp.json`.
  This is from the docs of Claude Code alone.

- **Codex.**
  `codex-rs/config/src/mcp_types.rs` has `startup_timeout_sec` and `tool_timeout_sec` in the table of a server,
  and `codex-rs/codex-mcp/src/rmcp_client.rs` gives their defaults: 30 and 300 seconds.
  The build of Codex reads its configuration back and fails on a key it doesn't know.

- **The connection at the start of a session ends after 30 seconds in each harness**, by its default.
  Claude Code has no field for it per server: `MCP_TIMEOUT` is a variable for all its servers.

- **The scripts of the fixed list copy a fragment unchanged.**
  The two of JSON put it in the object of its server,
  and the one of Codex puts it in the table of its server in `managed_config.toml`.
  `requirements.toml` gets the `identity` alone.

- **No parser of JSON** is in the base.

- **`tests/image.sh`** compares each fragment in the final image with the file of its plugin, byte for byte.

## Goals / Non-Goals

**Goals:**

- A call of a tool of the gateway ends after 300 seconds in each bundled harness.
- Each fragment gives the same number of seconds.
- A user sets another number in a copy of the plugin.

**Non-Goals:**

- A limit for the connection at the start of a session.
- A limit for the servers of other plugins.
- A setting of `config` for the number.

## Decisions

### 1. The limit goes in the fragments, and no script of a list changes

Each fragment gets one line, in the order of its keys.

`MCP_GATEWAY.opencode.json`:

```json
  "timeout": { "execution": 300000 },
```

`MCP_GATEWAY.claude.json`:

```json
  "timeout": 300000,
```

`MCP_GATEWAY.codex.toml`:

```toml
tool_timeout_sec = 300
```

- **The fragment is the place of the limit.**
  Each script copies a fragment unchanged into the file that its harness reads.
  The limit is part of the definition of a server in the fixed list,
  which `The settings oshbx may set` already gives as its exception, and the change doesn't edit a script of the list.
- **A default in the scripts of the list was the other option.**
  Each script would add the limit to a fragment that gives none.
  For Codex that is a line.
  For OpenCode and Claude Code it's text surgery on JSON in `sh`, with no parser:
  the script would have to find whether a fragment has a `timeout` of its own at the top level,
  and insert a key after its first `{`.
  A match on the text alone also finds the key in a nested object or in a string.
  Such a server then runs without the limit.
  The default adds a fourth exception to `The settings oshbx may set` and to its test.
  It also cuts the tools of plugins of the user that run longer than the default.
  A floor for every MCP server belongs in a change of `bundled-harnesses` on its own.
- **300 seconds** is the choice of the user, and the default of Codex.
  A tool of the gateway that pulls an image can outlast 60 seconds.
  In Claude Code, a `timeout` past 60000 also raises the limit of 60 seconds on each request of an HTTP server.
  Each of the three harnesses ends a call at 300 seconds.
- **The fragment of Codex sets the default of Codex.**
  Then all three files give one number, and the limit doesn't move with a new default of Codex.
- **The unit is the millisecond** in the two files of JSON and the second in the file of Codex.
  The test of `One limit` divides the two of milliseconds by 1000.
- **The connection keeps the default of each harness.**
  Each ends it after 30 seconds, so a gateway that is down at the start of a session already ends there.
  Claude Code can't set it per server.
- **A user sets another number in a copy of the plugin.**
  They copy its directory into the plugins directory of the oshbx config, as `An allowlist of their own` shows,
  and change the number under `image/`.
  The README says so.

### 2. The tests read the files of the plugin

- In `tests/bundled-plugins.bats`, one test per harness reads its fragment for the limit,
  with `jq` for the two of JSON and `grep` for the one of Codex.
  The test of `One limit` reads them all.
- The test of `The server in Codex` compares the whole file.
  Its expected text gets the new line.
- `tests/image.sh` doesn't change.
  It compares each fragment in the image with the file of its plugin.
- **A test against a gateway that stalls is for a machine with Docker and a gateway.**
  This sandbox has neither, and each field is from the source of its harness or from its docs.
  The image test in CI lists the servers, which shows that each harness still accepts its fragment.

### 3. The README and the docs page say the limit

Both get a section `The limit of a call`, after `The fixed list`.
It says what the limit is and why.
Then it gives the form of each harness, and the way to set another number in a copy of the plugin.
The docs page repeats the README in full (`A page for each plugin` of `documentation`), so it gets the section too.

## Risks / Trade-offs

- **A tool that runs past 5 minutes ends with an error.**
  The call fails, and what the tool started at the host goes on. → A copy of the plugin with another number.
  The README says so.
- **`timeout` in `managed-mcp.json` is from the docs of Claude Code alone.** → The image test in CI shows
  that Claude Code still lists the server.
  The cap itself is first seen in a session on a machine with a gateway: the check of the maintainer.
- **A harness stops knowing its field.**
  The build of Codex fails on a key it doesn't know. → The layer pins OpenCode by digest and Codex by version.
  If one of them drops the field, the limit is the default of that harness, and the image test still lists the server.
- **One number in three files.** → The test of `One limit` fails when one of them moves alone.

## Migration Plan

For a user with a tool of the gateway that runs past 5 minutes:

1. Copy the directory of the plugin into the plugins directory of the oshbx config.
2. Change the number in the three files under `image/`.
3. Build the chain again.

To roll back, remove the three lines.
Each harness returns to its default.
