# Claude

Claude Code as an agent of oshbx, run with `oshbx claude`.

- **Registers** the command `claude`, which a session runs in the sandbox.
- **Persists** `<sandbox>-claude` at `/sandbox/.local/share/claude`.
  It holds the sessions and the history of Claude Code, which a replacement sandbox keeps.
  The layer points `CLAUDE_CONFIG_DIR` there.
- **Copies in** at every push, into that same directory,
  each of these entries of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists.
  The entries are `CLAUDE.md`, `rules`, `settings.json`, `agents`, `commands`, `skills`, and `hooks`.
  The layer follows links.
- **Removes** what the agent may have planted in their place, before the copy and on every push.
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

That volume is at `CLAUDE_CONFIG_DIR`, and the sessions in it last longer than the sandbox.
They don't go into the checkout.

## The endpoints it needs

`network.yaml` names `api.anthropic.com` alone.
The sessions run with a key, and the auto-updater is off.

A profile that sets `ANTHROPIC_BASE_URL` changes the host for the binaries that may connect to it.
Add `/usr/local/bin/claude` to the `binaries` of your profile.

## The configuration of the sandbox

Both files under `/etc/claude-code` belong to root.
The agent can write anywhere in its home directory, so none of the files of the sandbox belong there.

- `managed-settings.json` turns off the auto-updater, the telemetry, and the error reporting.
  An update belongs in a new layer.
- `CLAUDE.md` is the managed instructions.
  It holds `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent.
  The file under `image/` links to it, and the build follows links,
  as the `sandbox.AGENTS.md` of the opencode agent does.
  They tell the agent what it works in, which is a snapshot whose work returns through a git merge.
  They also say what it can't do.

## Notes for maintainers

The documentation of Claude Code is the source of three details of this agent.
The version is in `image/package.json`.
The layer installs `@anthropic-ai/claude-code-` with `linux-x64`, `linux-x64-musl`, `linux-arm64`,
and `linux-arm64-musl`, each pinned by the integrity in `image/package-lock.json`.
The documentation also gives apt and apk repositories for `claude-code`.
The layer uses npm instead, which gives one way for every base.
The documentation names four hosts, `api.anthropic.com`, `claude.ai`, `platform.claude.com`, and `downloads.claude.ai`.
A check of the network ran on 2.1.340.
With the three other hosts unreachable, a session against a stand-in for the API made one request.

The sources are the pages on [setup](https://code.claude.com/docs/en/setup),
[the .claude directory](https://code.claude.com/docs/en/claude-directory),
[settings](https://code.claude.com/docs/en/settings),
[managed settings](https://code.claude.com/docs/en/managed-settings), [memory](https://code.claude.com/docs/en/memory),
[network configuration](https://code.claude.com/docs/en/network-config#network-access-requirements),
and [environment variables](https://code.claude.com/docs/en/env-vars).
