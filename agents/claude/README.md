# Claude

Claude Code, as an agent of oshbx: `oshbx claude`.

- **Registers:** the command `claude`, which a session runs in the sandbox.
- **Persists:** `<sandbox>-claude` at `/sandbox/.local/share/claude`.
  It holds the sessions and the history of Claude Code, which a replacement sandbox keeps.
  The layer points `CLAUDE_CONFIG_DIR` there.
- **Copies in:** at every push, into that same directory,
  each of these entries of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists: `CLAUDE.md`, `rules`,
  `settings.json`, `agents`, `commands`, `skills` and `hooks`.
  The layer follows links.
- **Removes:** what the agent may have planted in their place, before that and at every push:
  those entries and `plugins` in that directory, plus in HOME `.claude`, `.claude.json` and `CLAUDE.md`.

The copy goes in as it is on the host, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

## From the documentation of the agent

The documentation is the source of three details in this agent.
The version is in `image/package.json`.

### The binary, on each base

Claude Code does not publish an image.
For Linux it publishes a binary per architecture and libc.
The layer installs the four it needs from npm, `@anthropic-ai/claude-code-` with `linux-x64`, `linux-x64-musl`,
`linux-arm64` and `linux-arm64-musl`, and keeps the one that runs on the base: the architecture of the build first,
glibc before musl.
Alpine gets a musl one, with the `libstdc++` and `libgcc` it needs.
When none runs, the build stops and names the base.

The documentation also gives apt and apk repositories for `claude-code`.
The layer uses npm instead, which gives one way for every base,
with each package pinned by the integrity in `image/package-lock.json`.

Source: the [setup page](https://code.claude.com/docs/en/setup).

### Where it keeps its configuration and its state

- `~/.claude/` holds `settings.json`, the sessions under `projects/<project>/`, `history.jsonl`, `.credentials.json`,
  the plugins, and the instructions and the extensions of the user: `CLAUDE.md`, `rules`, `agents`, `commands`,
  `skills` and `hooks`.
  `~/.claude.json` holds the account, the trusted projects and the MCP servers of the user.
- `CLAUDE_CONFIG_DIR` moves the settings, the session history, the plugins and `.claude.json` to the directory it names.
- `/etc/claude-code/managed-settings.json` holds the managed settings, which no user can override.
  `/etc/claude-code/CLAUDE.md` holds the managed instructions, which every session on the machine reads.

The volume is at `CLAUDE_CONFIG_DIR`: the sessions last longer than the sandbox,
and none of them goes into the checkout.

Sources: the pages on [the .claude directory](https://code.claude.com/docs/en/claude-directory),
[settings](https://code.claude.com/docs/en/settings),
[managed settings](https://code.claude.com/docs/en/managed-settings),
and [memory](https://code.claude.com/docs/en/memory).

### The endpoints it needs

The documentation names four hosts: `api.anthropic.com`, `claude.ai`, `platform.claude.com` and `downloads.claude.ai`.
`network.yaml` names `api.anthropic.com` alone: the sessions run with a key, and the auto-updater is off.
Checked on 2.1.340: with the three other hosts unreachable, a session against a stand-in for the API made one request.

A profile that sets `ANTHROPIC_BASE_URL` changes the host for the binaries that may connect to it:
add `/usr/local/bin/claude` to the `binaries` of your profile.

Source: the page on [network configuration](https://code.claude.com/docs/en/network-config#network-access-requirements).

Run `oshbx plugins enable anthropic` and `oshbx setup`.
The [anthropic](../../plugins/anthropic/README.md) plugin brings the profile.
The key is `openshell/ANTHROPIC_API_KEY` in `pass`,
or an entry of account `ANTHROPIC_API_KEY` in the keychain or in the Secret Service.
The READMEs of [keychain-macos](../../plugins/keychain-macos/README.md)
and [secret-service-linux](../../plugins/secret-service-linux/README.md) give the command that adds it.
Claude Code sends `ANTHROPIC_API_KEY` in the `x-api-key` header, not as a Bearer token.
Source: the page on [environment variables](https://code.claude.com/docs/en/env-vars).

## The configuration of the sandbox

Both files under `/etc/claude-code` belong to root.
The agent can write anywhere in its HOME, so none of the files of the sandbox belong there.

- `managed-settings.json` turns off the auto-updater, the telemetry, and the error reporting.
  An update belongs in a new layer.
- `CLAUDE.md` is the managed instructions.
  It holds `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent,
  as the `sandbox.AGENTS.md` of the opencode agent does: the file under `image/` links to it,
  and the build follows links.
  They tell the agent what it works in (a snapshot, whose work returns through a git merge) and what it can't do.

Sources: the pages on [environment variables](https://code.claude.com/docs/en/env-vars),
[Memory](https://code.claude.com/docs/en/memory).
