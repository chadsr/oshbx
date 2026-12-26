# `claude` harness

Claude Code as a harness of oshbx, with `oshbx claude`.
A harness is the plugin that runs the agent.

- **Registers** the command `claude`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/claude` with a `persist` line of its `plugin.conf`.
  It holds the sessions and the history of Claude Code. oshbx saves it on the machine at the end of a pull,
  under `<sandbox>.state/` in `~/.local/state/oshbx-sync/`, and a replacement sandbox gets it back.
  `oshbx prune --state` removes the saved state.
  The layer points `CLAUDE_CONFIG_DIR` there.
- **Copies in** at every push, into that same directory, each of `CLAUDE.md`, `rules`, `settings.json`, `agents`,
  `commands`, `skills`, and `hooks` of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists.
  The layer follows links.
- **Removes** what the agent may have planted in their place before the copy of every push.
  That's those entries and `plugins` in that directory, plus `.claude`, `.claude.json`,
  and `CLAUDE.md` in the home directory.

The copy goes in unchanged from the host, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

## What oshbx sets

`/etc/claude-code/managed-settings.json` belongs to root,
and Claude Code reads it over every settings file of the host that a push copies in.
The configuration of the host adds to it. oshbx sets these, and the file leaves every other setting alone.

- **Freedom of the agent.**
  `permissions.defaultMode` is `bypassPermissions`, which skips every question of permission,
  and `skipDangerousModePermissionPrompt` answers the warning of that mode.
  Without them, Claude Code asks before each edit and command, and its first session stops on the warning.
  `sandbox.enabled` is `false`.
  Without it, a `settings.json` of the host that turns the sandbox of Claude Code on would stop each command,
  because that sandbox can't start in this one.
- **What the sandbox needs to work.**
  `CLAUDE_CONFIG_DIR` points at the directory that holds the sessions, which oshbx saves on the machine.
  It's `readonly` in `/etc/profile.d/claude.sh`.
  Without it, the sessions would stay in the sandbox.
  `/etc/claude-code/CLAUDE.md` holds the instructions of oshbx.
  Without them, the agent wouldn't know how its work returns.
- **The pair for a pinned image.**
  `DISABLE_AUTOUPDATER`, `DISABLE_TELEMETRY` and `DISABLE_ERROR_REPORTING` in `env`.
  Without them, Claude Code would try to replace a binary that the image pins, or to reach hosts that the policy blocks.

## What it still asks

No setting of oshbx removes what Claude Code asks by itself.
That's the dialog on trusting the folder, the `AskUserQuestion` tool when Claude puts a question to you,
and the MCP tools marked `requiresUserInteraction`.
It's also the prompt before `rm` or `rmdir` on the checkout, on the home directory, or on a directory at the root.
Without an answer for two minutes, that prompt denies the command and tells Claude what to do instead,
and a session that nobody attends goes on.

## Extending and overriding

**A layer extends with** a file in `/etc/claude-code/managed-settings.d/`.
A plugin of yours copies it there in its `image/Dockerfile`.
Claude Code merges the files of that directory after `managed-settings.json`. oshbx puts nothing in this place.

**A layer overrides by** the same file, in which a value replaces the one of oshbx.
Lists combine, and `env` merges variable by variable.

**An MCP server goes through a plugin.**
`/etc/claude-code/managed-mcp.json` is the fixed list of MCP servers.
Claude Code takes its MCP servers from that file alone.
A server in a `.mcp.json`, in `~/.claude.json` or in `--mcp-config` doesn't load.
A plugin adds one with a file in `/etc/claude-code/mcp/`, named after the server,
and a `RUN` line in its `image/Dockerfile`:

```dockerfile
COPY my-server.json /etc/claude-code/mcp/my-server.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
```

The `RUN` line runs the script that writes the list.
A plugin that sorts later by name replaces a server of the same filename.
`docker-mcp` adds `MCP_GATEWAY` to the list when it's on.

**A rule that asks goes through a plugin.**
The plugin puts a file in `/etc/claude-code/managed-settings.d/`, named after it, with the rule under `permissions.ask`.
Claude Code merges the file itself, and no script of oshbx applies it.
The rule asks in `bypassPermissions`, and an `allow` in the settings of the host or of a project doesn't lift it.
A plugin that sorts later by name replaces a file of the same name.
`github` adds its rules when it's on.

Turn it on with `oshbx plugins enable claude docker pass anthropic`, then `oshbx setup`.
The `anthropic` plugin brings the profile.
The key is `openshell/ANTHROPIC_API_KEY` in `pass`,
or an entry of account `ANTHROPIC_API_KEY` in the keychain or in the Secret Service.
Claude Code sends the key in the `x-api-key` header.
The [claude](https://chadsr.github.io/oshbx/plugins/claude.html) page of the docs has more.
