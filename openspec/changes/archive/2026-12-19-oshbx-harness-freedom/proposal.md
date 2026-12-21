# Proposal

## Why

oshbx doesn't enforce a policy of its own in the sandbox: OpenShell does.
The agent should then be free to do as it wishes inside, to the same degree in every harness oshbx bundles.
Today the two differ in what they ask about or refuse.
OpenCode's bundled configuration denies the agent every MCP server,
and its built-in permissions include an `ask` for a `.env` file that the bundled configuration doesn't lift,
though `--with .env` sends one in for the agent to read.
Claude Code asks before most edits and commands, or runs a classifier over them, depending on the model,
and its own sandbox waits for the configuration a push copies in.

## What Changes

- **Equal freedom.**
  The bundled configuration of each harness turns off the sandbox of the harness and denies nothing.
  The agent acts without asking, and whatever a push sends into the sandbox is there for it to read.
- **What oshbx sets applies over what the user sets.**
  It's under `/etc` and belongs to root.
  The configuration a push copies in adds to it.
- **A layer of the user extends or overrides it.**
  The README of each harness gives the place a layer adds to, which oshbx leaves empty,
  and says how a later layer replaces what oshbx set.
- **Only what the sandbox needs is set.**
  Apart from the freedom of the agent, what the sandbox needs to work, and the pair for a pinned image,
  the bundled configuration leaves each setting of a harness at its default.
- **OpenCode.**
  `opencode.jsonc` loses `policies` and its `update` line.
  OpenCode reads `update` from the configuration folder of the user alone,
  so `OPENCODE_DISABLE_AUTOUPDATE=1` turns the self-updater off.
  Its permissions allow reading `*.env` and `*.env.*`.
- **Claude Code.**
  `managed-settings.json` turns the sandbox of Claude Code off
  and sets `permissions.defaultMode` to `bypassPermissions`.
  With `skipDangerousModePermissionPrompt` it answers the warning of that mode for all sessions.
- **Each README lists what its harness keeps.**
  No setting removes the `rm` prompt of Claude Code or the `question` tool of OpenCode.
- **BREAKING:** in the sandbox, Claude Code ignores `sandbox.enabled`
  and `permissions.defaultMode` from the configuration of the host.
  OpenCode no longer denies an MCP server either.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-harnesses`: gains requirements on the freedom of an agent and on what a push sends in.
  Others put what oshbx sets over what the user sets, and limit the settings oshbx may set.
  A last one covers the place a layer extends or overrides.
  The sandbox configuration of OpenCode loses the MCP policies and allows reading `.env` files.
  `oshbx-plugin-groups` creates this spec, and it's archived first.

## Impact

- **Code:** `plugins/opencode/image/opencode.jsonc` and `plugins/claude/image/managed-settings.json`.
- **Tests:** `tests/bundled-harnesses.bats` gets a test by scenario, and its OpenCode assertions change.
- **Documentation:** the README and the docs page of the opencode harness and of the claude harness.
- **A harness that comes later,** Codex for one, conforms to the same requirements.
