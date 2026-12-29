# Design

## Context

- The configuration oshbx bundles for OpenCode is `/etc/opencode/opencode.jsonc`.
  OpenCode loads it after the configuration of the user, so it wins.
  Its `policies` deny every MCP server, and neither the user nor a repository can lift a system deny.
- The configuration oshbx bundles for Claude Code is `/etc/claude-code/managed-settings.json`,
  with three variables in `env`.
  Managed settings apply over every other settings file of Claude Code.
- OpenCode 2.5.1 has no sandbox of its own.
  The built-in agents of OpenCode start from `* → allow`, with an `ask` on reading `*.env` and `*.env.*`.
- Claude Code 2.1.347 starts in `auto` on a recent model and in `default` otherwise.
  Both ask.
  Its sandbox is off until a settings file turns it on, and it can't start in the sandbox.
  `bypassPermissions` skips every question but a few that belong to the harness.
- OpenCode 2.5.1 has no usage telemetry.
  It exports OpenTelemetry alone, and only with `OTEL_EXPORTER_OTLP_ENDPOINT` set.
- See proposal.md for why the two should behave the same.
- `oshbx-plugin-groups` is archived first.
  It moves the two harnesses to `plugins/`, builds the layers of every plugin in name order,
  and replaces the spec `bundled-agents` with `bundled-harnesses`.

## Goals / Non-Goals

**Goals:**

- The same freedom for each harness, set in the file oshbx bundles.
- A rule for what oshbx may set in that file, for the harnesses to come.
- A place for the configuration of a user, next to the file of oshbx and below it.

**Non-Goals:**

- Removing what a harness asks by itself: the `rm` prompt of Claude Code and the questions on trust.
- A policy of oshbx.
  OpenShell confines the network and the filesystem.

## Decisions

### 1. The freedom is set in the file oshbx bundles, not by the command of a session

`managed-settings.json` gets `permissions.defaultMode: "bypassPermissions"`,
`skipDangerousModePermissionPrompt: true` and `sandbox.enabled: false`.
A session still runs plain `claude`.
Managed settings apply over the `settings.json` a push copies in,
so a `sandbox.enabled` or a `defaultMode` on the host changes nothing in the sandbox.

*Alternative:* `oshbx claude` runs `claude --dangerously-skip-permissions`.
That covers the mode and the warning.
The sandbox of Claude Code, though, would still follow the configuration of the host.
One setting of the agent would be in a second place.

### 2. OpenCode gets two permissions and loses its policies

The permissions allow `read` on `*.env` and `*.env.*`.
A file sent in with `--with` is there to be read.
The `policies` block goes.
It was the one place where oshbx restricted an agent, and the network policy of OpenShell already confines the servers.
The `external_directory` allow goes with it, since each agent allows that by default.

The layer of `docker-mcp` ran `awk` on `/etc/opencode/opencode.jsonc`.
It added an `mcp.use` allow for its server to the `policies` block, and its build failed when the block was missing.
With nothing denied, an allow lifts nothing.
The step goes with the block, and the `opencode.json` of `docker-mcp` stays as it is.

### 3. The `rm` prompt of Claude Code remains

Claude Code asks before `rm` or `rmdir` on the checkout, on HOME or on a directory at the root,
even in `bypassPermissions`.
Without an answer for two minutes it denies the command and tells Claude what to do instead.
A session nobody attends goes on.
The prompt guards what the sandbox hands back.
An emptied checkout would return through the merge as deletions, and HOME holds the volumes of every harness.
`CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1` removes it. oshbx leaves that variable to the user:
what a harness keeps belongs to the harness.

### 4. `opencode.jsonc` loses its `update` key

OpenCode 2.5.1 reads `update` from `~/.config/opencode` alone, so the key in `/etc/opencode` doesn't apply.
`OPENCODE_DISABLE_AUTOUPDATE=1` turns the updater off before any file is read.
The README credits the variable.

### 5. Each setting is of a kind, and the README says why

A setting in a bundled file is of one of the kinds below, or oshbx doesn't set it.

| Kind | Settings of today | What fails without it |
| --- | --- | --- |
| The freedom of the agent | `bypassPermissions`, `skipDangerousModePermissionPrompt`, `sandbox.enabled: false`, the two `read` permissions | Claude Code asks before each edit and command, and its first session stops on a warning. OpenCode asks before a `.env` file. |
| What the sandbox needs to work | `CLAUDE_CONFIG_DIR`, the instructions file | The sessions would stay in the sandbox. The agent wouldn't know how work returns. |
| The pair for a pinned image | `DISABLE_AUTOUPDATER`, `DISABLE_TELEMETRY`, `DISABLE_ERROR_REPORTING`, `OPENCODE_DISABLE_AUTOUPDATE` | Claude Code would try to replace a binary the image pins, or to reach hosts the policy blocks. OpenCode would try to replace the binary. |

The README of each harness lists its settings under these kinds.
OpenCode has no telemetry to turn off, and the README says so.
Its self-updater is turned off by `OPENCODE_DISABLE_AUTOUPDATE=1`, which `/etc/profile.d/opencode.sh` holds.
`DO_NOT_TRACK=1` comes from the base, for the tools that read it.

### 6. Extend and override

oshbx builds the layers of every plugin that is on, in name order,
and a later layer replaces the file of an earlier one.
A plugin of the user with an `image/` directory can then add a file next to the one of oshbx, or replace it.
To replace it, the plugin sorts after the harness by name.

| Harness | File of oshbx | A layer extends with | A layer overrides by |
| --- | --- | --- | --- |
| OpenCode | `/etc/opencode/opencode.jsonc` | `/etc/opencode/opencode.json`, and `agents/`, `commands/`, `skills/` and `plugins/` there | replacing `opencode.jsonc` |
| Claude Code | `/etc/claude-code/managed-settings.json` | a file in `/etc/claude-code/managed-settings.d/`, and `managed-mcp.json` | the same file, since a value in it replaces the one of oshbx |

- OpenCode loads `opencode.json` before `opencode.jsonc` in one directory.
  The arrays of `permissions` and `instructions` combine, and a value in `opencode.json` loses.
  `opencode.json` extends and doesn't override.
- Claude Code merges `managed-settings.json` first and then every file of `managed-settings.d/` in alphabetical order.
  A value in a later file replaces an earlier one.
  Lists combine, and `env` merges variable by variable.
  Each thing oshbx sets is one value and not a list, so one drop-in file both extends and overrides.
- oshbx puts nothing in the places a layer extends with.
  `opencode.json` and `managed-settings.d/` are the user's.
- `docker-mcp`, a plugin oshbx bundles,
  copies an `opencode.json` to `/etc/opencode/opencode.json` when the user turns it on.
  A plugin of the user with a file of that name then replaces it, by name order.
  The layer of `docker-mcp` can replace a file of the user in the same way.
  The README of OpenCode says so.

## Risks / Trade-offs

- [The docs of Claude Code describe a build newer than 2.1.347.] → Each key is older than the pin.
  A session in the image has not confirmed that none asks.
- [A `.env` file in the checkout is readable without a question.] → It is what `--with` asks for,
  and the agent could read every other file already.
- [An MCP server from the host or a repository now runs in OpenCode.
  That is new with this change.] → The network policy of OpenShell still confines what it reaches,
  as for any other tool.
- [An `ask` or `deny` rule in the `settings.json` of the host still asks in `bypassPermissions`.] →
  That is the configuration of the user.
  The README says so.
