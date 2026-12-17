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

The copy that goes in is the configuration of the host as it's, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

## From the documentation of the agent

The documentation is the source of three details in this agent.
The version is in `image/package.json`.

### The binary, on each base

Claude Code does not publish an image.
For Linux it publishes a binary per architecture and libc, among them `linux-x64` and `linux-x64-musl` for x86_64,
and `linux-arm64` and `linux-arm64-musl` for aarch64.
The layer installs the four from npm, the packages `@anthropic-ai/claude-code-linux-x64`,
`@anthropic-ai/claude-code-linux-x64-musl`,
`@anthropic-ai/claude-code-linux-arm64` and `@anthropic-ai/claude-code-linux-arm64-musl`,
and keeps the binary that runs on the base.
It tries the one for the architecture of the build first, with glibc before musl, then the other architecture.
Alpine, built on musl, gets a musl one, with the `libstdc++` and `libgcc` it needs.
A base of your own built on glibc gets a glibc one.
When none runs, the build stops and names the base.

The documentation also gives package repositories, apt and apk, for `claude-code`.
They install one version for the base and don't update on their own.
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

The volume is at `CLAUDE_CONFIG_DIR` because the sessions of the sandbox last longer than the sandbox,
and none of them goes into the checkout.

Sources: the pages on [the .claude directory](https://code.claude.com/docs/en/claude-directory),
[settings](https://code.claude.com/docs/en/settings),
[managed settings](https://code.claude.com/docs/en/managed-settings),
and [memory](https://code.claude.com/docs/en/memory).

### The endpoints it needs

The documentation names four: `api.anthropic.com`, `claude.ai`, `platform.claude.com` and `downloads.claude.ai`.
A run with an API key can do without `claude.ai` and `platform.claude.com`.

`network.yaml` names `api.anthropic.com` alone.
The auto-updater is off, so `downloads.claude.ai` isn't reached, and the sessions of the sandbox run with a key.
Checked on 2.1.340: with the three other hosts unreachable, a session against a stand-in for the API made one request,
to the host of `ANTHROPIC_BASE_URL`.
A profile that sets `ANTHROPIC_BASE_URL` changes the host for the binaries that may connect to it:
add `/usr/local/bin/claude` to the `binaries` of your profile.

Source: the page on [network configuration](https://code.claude.com/docs/en/network-config#network-access-requirements).

## The configuration of the sandbox

Both files under `/etc/claude-code` belong to root.
The agent can write anywhere in its HOME, so none of the files of the sandbox belong there.

- `managed-settings.json` turns off the auto-updater, the telemetry, and the error reporting.
  The agent can't update what it can't write, and an update belongs in a new layer.
- `CLAUDE.md` is the managed instructions.
  It tells the agent what it works in.
  Work returns through a git merge: commit on the branch it started from, or leave the edits uncommitted.
  The checkout is a snapshot.
  It also says what the agent can't do.
  It's a link, like the `sandbox.AGENTS.md` of the opencode agent, to the instructions of oshbx for every agent:
  `lib/oshbx/sandbox.AGENTS.md`.
  The build follows links.

Sources: the pages on [environment variables](https://code.claude.com/docs/en/env-vars),
[Memory](https://code.claude.com/docs/en/memory).
