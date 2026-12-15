# claude

Claude Code, as an agent of oshbx: `oshbx claude`.

- **Registers:** the command `claude`, which a session runs in the sandbox.
- **Persists:** `<sandbox>-claude` at `/sandbox/.local/share/claude`.
  It holds the sessions and the history of Claude Code, which a replacement sandbox keeps.
  The layer points `CLAUDE_CONFIG_DIR` there.
- **Copies in:** at every push, into that same directory,
  each of these entries of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists: `CLAUDE.md`, `rules`,
  `settings.json`, `agents`, `commands`, `skills` and `hooks`.
  Links are followed.
- **Removes:** before that, at every push, what the agent may have planted in their place:
  those entries and `plugins` in that directory, and in HOME `.claude`, `.claude.json` and `CLAUDE.md`.

The copy that goes in is the configuration of the host as it is, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

## From the documentation of Claude Code

Three things of this agent are taken from the documentation, each with its source.
The version is in `image/package.json`.

### The binary, on each base

Claude Code publishes no image.
For Linux it publishes a binary per platform,
among them one for glibc (`linux-x64`) and one for musl (`linux-x64-musl`).
The layer installs both from npm, the packages `@anthropic-ai/claude-code-linux-x64`
and `@anthropic-ai/claude-code-linux-x64-musl`, and keeps the one that runs on the base: on alpine the musl one,
with the `libstdc++` and `libgcc` it needs; on a base of your own built on glibc, the other.
When neither runs, the build stops and names the base.
Both binaries are for x86_64.

The documentation also gives package repositories, apt and apk, for `claude-code`;
they install one version for the base and do not update on their own.
The layer uses npm instead: one way for every base, each package pinned by the integrity in `image/package-lock.json`.

Source: [Setup](https://code.claude.com/docs/en/setup).

### Where it keeps its configuration and its state

- `~/.claude/` holds `settings.json`, the sessions under `projects/<project>/`, `history.jsonl`, `.credentials.json`,
  the plugins, and the instructions and the extensions of the user: `CLAUDE.md`, `rules`, `agents`, `commands`,
  `skills` and `hooks`.
  `~/.claude.json` holds the account, the trusted projects and the MCP servers of the user.
- `CLAUDE_CONFIG_DIR` moves the settings, the session history, the plugins and `.claude.json` to the directory it names.
- `/etc/claude-code/managed-settings.json` holds the managed settings, which no user can override.
  `/etc/claude-code/CLAUDE.md` holds the managed instructions, which every session on the machine reads.

That is why the volume is at `CLAUDE_CONFIG_DIR`: the sessions of the sandbox outlive it,
and nothing of them lands in the checkout.

Sources: [The .claude directory](https://code.claude.com/docs/en/claude-directory),
[Settings](https://code.claude.com/docs/en/settings),
[Managed settings](https://code.claude.com/docs/en/managed-settings), [Memory](https://code.claude.com/docs/en/memory).

### The endpoints it needs

The documentation names four: `api.anthropic.com`, `claude.ai`, `platform.claude.com` and `downloads.claude.ai`.
A run with an API key can do without `claude.ai` and `platform.claude.com`.

`network.yaml` names `api.anthropic.com` alone.
The auto-updater is off, so `downloads.claude.ai` is not reached, and the sessions of the sandbox run with a key.
Checked on 2.1.340: with the three other hosts unreachable, a session against a stand-in for the API made one request,
to the host of `ANTHROPIC_BASE_URL`.
A profile that sets it names its own host, for the binaries that may reach it:
add `/usr/local/bin/claude` to the `binaries` of your profile.

Source: [Network configuration](https://code.claude.com/docs/en/network-config#network-access-requirements).

## The configuration of the sandbox

Both files under `/etc/claude-code` belong to root: the agent can write anywhere in its HOME,
so nothing of the sandbox lives there.

- `managed-settings.json` turns off the auto-updater, the telemetry and the error reporting.
  The agent cannot update what it cannot write, and an update belongs in a new layer.
- `CLAUDE.md` is the managed instructions.
  It tells the agent what it works in: that work returns through a git merge
  (commit on the branch it started from, or leave the edits uncommitted),
  that the checkout is a snapshot, and what it cannot do.
  It is a link, like the `sandbox.AGENTS.md` of the opencode agent, to the instructions of oshbx for every agent:
  `lib/oshbx/sandbox.AGENTS.md`.
  The build follows links.

Sources: [Environment variables](https://code.claude.com/docs/en/env-vars),
[Memory](https://code.claude.com/docs/en/memory).
