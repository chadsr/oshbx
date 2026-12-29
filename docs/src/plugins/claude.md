# `claude` plugin

Claude Code as a harness of oshbx, with `oshbx claude`.
A harness is the plugin that runs the agent.

- **Registers** the command `claude`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/claude` with a `persist` line of its `plugin.conf`.
  It holds the sessions and the history of Claude Code,
  and the layer points `CLAUDE_CONFIG_DIR` there. oshbx saves it on the machine
  as [saved state](../configuration.md#saved-state).
- **Copies in** at every push, into that same directory, each of `CLAUDE.md`, `rules`, `settings.json`, `agents`,
  `commands`, `skills`, and `hooks` of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists.
  The layer follows links.
- **Removes** what the agent may have planted in their place before the copy of every push.
  That's those entries and `plugins` in that directory, plus `.claude`, `.claude.json`,
  and `CLAUDE.md` in the home directory.

The copy goes in unchanged from the host, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

## Turn it on

Run `oshbx plugins enable anthropic` and `oshbx setup`.
The [anthropic](anthropic.md) plugin brings the profile.
The key is `openshell/ANTHROPIC_API_KEY` in `pass`,
or an entry of account `ANTHROPIC_API_KEY` in the keychain or in the Secret Service.
The pages of [keychain-macos](keychain-macos.md) and [secret-service-linux](secret-service-linux.md) give the command
that adds it.
Claude Code sends `ANTHROPIC_API_KEY` in the `x-api-key` header, not as a Bearer token.

## The binary on each base

Claude Code doesn't publish an image.
For Linux it publishes a binary per architecture and libc.
The layer installs the four it needs from npm and keeps the one that runs on the base.
It takes the architecture of the build first, and glibc before musl.
Alpine gets a musl one, with the `libstdc++` and `libgcc` it needs.
When none runs, the build stops and names the base.

## Where it keeps its configuration and its state

- `~/.claude/` holds `settings.json`, the sessions under `projects/<project>/`, `history.jsonl`, `.credentials.json`,
  the plugins, and the instructions and the extensions of the user.
  The instructions and the extensions are `CLAUDE.md`, `rules`, `agents`, `commands`, `skills`, and `hooks`.
- `~/.claude.json` holds the account, the trusted projects, and the MCP servers of the user.
- `CLAUDE_CONFIG_DIR` moves the settings, the session history, the plugins,
  and `.claude.json` to the directory it names.
- `/etc/claude-code/managed-settings.json` holds the managed settings, which no user can override.
  `/etc/claude-code/CLAUDE.md` holds the managed instructions, which every session on the machine reads.

The sessions last longer than the sandbox and don't go into the checkout.

## The endpoints it needs

`network.yaml` names `api.anthropic.com` alone.
The sessions run with a key, and the auto-updater is off.

A profile that sets `ANTHROPIC_BASE_URL` changes the host for the binaries that may connect to it.
Add `/usr/local/bin/claude` to the `binaries` of your profile.

## The configuration of the sandbox

Both files under `/etc/claude-code` belong to root: the agent can write anywhere in its home directory.
The configuration of the host adds to it. oshbx sets these, and the file leaves every other setting alone.

- **Freedom of the agent.**
  `permissions.defaultMode` is `bypassPermissions`, which skips every question of permission,
  and `skipDangerousModePermissionPrompt` answers the warning of that mode.
  Without them, Claude Code asks before each edit and command, and its first session stops on the warning.
  `sandbox.enabled` is `false`.
  Without it, a `settings.json` of the host that turns the sandbox of Claude Code on would stop each command.
  That sandbox can't start in this one.
- **What the sandbox needs to work.**
  `CLAUDE_CONFIG_DIR` is `readonly` in `/etc/profile.d/claude.sh` and points at the directory that holds the sessions.
  Without it, the sessions would stay in the sandbox.
  `CLAUDE.md` holds `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent,
  which tell it what it works in and what it can't do.
  The file under `image/` links to it, and the build follows links.
  Without them, the agent wouldn't know how its work returns.
- **The pair for a pinned image.**
  `env` turns off the auto-updater, the telemetry, and the error reporting.
  An update belongs in a new layer.
  Without them, Claude Code would try to replace a binary that the image pins, or to reach hosts that the policy blocks.

No setting of oshbx removes what Claude Code asks by itself.
That's the dialog on trusting the folder, the `AskUserQuestion` tool when Claude puts a question to you,
and the MCP tools marked `requiresUserInteraction`.
It's also the prompt before `rm` or `rmdir` on the checkout, on the home directory, or on a directory at the root.
Without an answer for two minutes, that prompt denies the command and tells Claude what to do instead.
A session that nobody attends goes on.

A layer extends the bundled configuration with a file in `/etc/claude-code/managed-settings.d/`.
A plugin of yours copies it there in its `image/Dockerfile`.
Claude Code merges the files of that directory after `managed-settings.json`. oshbx puts nothing in this place.
A layer overrides the bundled configuration by the same file, in which a value replaces the one of oshbx.
Lists combine, and `env` merges variable by variable.
A plugin that replaces `managed-settings.json` itself must sort after `claude` by name,
since a later layer replaces the file of an earlier one.

`/etc/claude-code/managed-mcp.json` is the fixed list of MCP servers.
Claude Code takes its MCP servers from that file alone.
A server in a `.mcp.json`, in `~/.claude.json` or in `--mcp-config` doesn't load.
A plugin adds one with a file in `/etc/claude-code/mcp/`, named after the server,
and a `RUN` line in its `image/Dockerfile`:

```dockerfile
COPY my-server.json /etc/claude-code/mcp/my-server.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
```

A plugin that sorts later by name replaces a server with the same filename.
`docker-mcp` adds `MCP_GATEWAY` to the list when it's on.

**A rule that asks goes through a plugin.**
The plugin puts a file in `/etc/claude-code/managed-settings.d/`, named after it, with the rule under `permissions.ask`.
Claude Code merges the file itself, and no script of oshbx applies it.
The rule asks in `bypassPermissions`, and an `allow` in the settings of the host or of a project doesn't lift it.
A plugin that sorts later by name replaces a file of the same name.
`github` adds its rules when it's on.

## Notes for maintainers

The version is in `image/package.json`, and `image/package-lock.json` pins the integrity of each package.
The layer installs the packages from npm, which gives one way for every base.
The documentation names four hosts, `api.anthropic.com`, `claude.ai`, `platform.claude.com`, and `downloads.claude.ai`.
A check of the network ran on 2.1.340: with the three other hosts unreachable, a session made one request.

The docs of Claude Code are the source of this page.
Some are the pages on [setup](https://code.claude.com/docs/en/setup),
[the .claude directory](https://code.claude.com/docs/en/claude-directory)
and [settings](https://code.claude.com/docs/en/settings).
The rest are the pages on [managed settings](https://code.claude.com/docs/en/managed-settings),
[memory](https://code.claude.com/docs/en/memory),
[network configuration](https://code.claude.com/docs/en/network-config#network-access-requirements)
and [environment variables](https://code.claude.com/docs/en/env-vars).
