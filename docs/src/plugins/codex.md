# `codex` plugin

Codex as a harness of oshbx, with `oshbx codex`.
A harness is the plugin that runs the agent.

- **Registers** the command `codex`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/codex` with a `persist` line of its `plugin.conf`.
  It holds the sessions and the history of Codex,
  and the layer points `CODEX_HOME` there. oshbx saves it on the machine
  as [saved state](../configuration.md#saved-state).
- **Copies in** at every push, into that same directory, each of `config.toml`, `AGENTS.md`,
  and `skills` of the host's `${CODEX_HOME:-$HOME/.codex}` that exists.
  The layer follows links.
  A push then adds a line to `config.toml` that marks the checkout as trusted, when the file doesn't have its path yet.
  Without the line, Codex asks at each session about trusting the folder.
- **Removes** what the agent may have planted in their place before the copy of every push.
  That's those three entries in that directory, and four more that Codex reads there.
  `AGENTS.override.md` takes the place of `AGENTS.md`.
  `hooks.json` and `agents` hold hooks and instructions, and `rules` holds what Codex may run without asking.
  A rule written in a session lasts until the next push.

The copy goes in unchanged from the host, and `auth.json` stays out.
The key comes from the profile.

## Turn it on

Run `oshbx plugins enable codex docker pass openai` and `oshbx setup`.
The [openai](openai.md) plugin brings the profile.
The key is `openshell/OPENAI_API_KEY` in `pass`,
or an entry of account `OPENAI_API_KEY` in the keychain or in the Secret Service.
The pages of [keychain-macos](keychain-macos.md) and [secret-service-linux](secret-service-linux.md) give the command
that adds it.
Codex reads the key from `CODEX_API_KEY`, and the command `codex` copies `OPENAI_API_KEY` there.
Codex sends the key as a Bearer token in the `authorization` header.

## The binary on each base

Codex has no official image.
It's published on npm as a shim of Node with a platform package per target.
For Linux it publishes a static binary per architecture, built for musl.
The layer lists the package of npm and keeps the build of Linux that runs on the base.
It takes the architecture of the build alone, since a static binary doesn't need the libc of the base.
When none runs, the build stops and names the base.

The layer keeps the package the way npm lays it out, under `/usr/local/lib/codex`.
Codex looks for `rg`, `bwrap` and `codex-code-mode-host` there.
A wrapper of three lines at `/usr/local/bin/codex` runs the binary of that package.

## Where it keeps its configuration and its state

- `$CODEX_HOME/` holds `config.toml`, `AGENTS.md`, `auth.json`, the sessions under `sessions/`, `history.jsonl`,
  and the SQLite state of Codex.
- `CODEX_HOME` moves them to the directory it names.
- `/etc/codex/config.toml` holds the configuration of the system, which Codex reads under the `config.toml` of the user.
- `/etc/codex/managed_config.toml` and `/etc/codex/requirements.toml` hold the managed settings,
  which no user can override.
  Codex reads them over every other layer.

The sessions last longer than the sandbox and don't go into the checkout.

## The endpoints it needs

`network.yaml` names `api.openai.com` alone.
The sessions run with a key, and the update check is off.

A provider profile of OpenShell names the host of its models, for the binaries that may connect to it.
Add `/usr/local/lib/codex/bin/codex` to the `binaries` of your profile,
as the `profile.yaml` of a bundled provider plugin shows.

## The configuration of the sandbox

Both files under `/etc/codex` belong to root: the agent can write anywhere in its home directory.
The configuration of the host adds to them. oshbx sets these, and the files leave every other setting alone.

- **Freedom of the agent.**
  `sandbox_mode` is `danger-full-access` in `managed_config.toml`.
  Without it, each command would fail,
  because the sandbox of Codex needs a user namespace that the sandbox of OpenShell doesn't give.
- **What the sandbox needs to work.**
  `CODEX_HOME` is `readonly` in `/etc/profile.d/codex.sh` and points at the directory that holds the sessions.
  Without it, the sessions would stay in the sandbox.
  `additional_developer_instructions` in `requirements.toml` holds `lib/oshbx/sandbox.AGENTS.md`,
  the instructions of oshbx for every agent, which tell it what it works in and what it can't do.
  The file under `image/` links to it, and the build follows links.
  Without them, the agent wouldn't know how its work returns.
  The wrapper at `/usr/local/bin/codex` exports `CODEX_API_KEY` when `OPENAI_API_KEY` is there.
  Without it, Codex would ask you to sign in.
- **The pair for a pinned image.**
  `check_for_update_on_startup`, `analytics.enabled` and `feedback.enabled` are `false` in `managed_config.toml`,
  and `features.in_app_updates` is `false` in `requirements.toml`.
  An update belongs in a new layer.
  Without them, Codex would try to reach the hosts of its update check and of its telemetry, which the policy blocks.
  `codex update` would try to replace a binary that the image pins.

No setting of oshbx removes what Codex asks by itself.
That's the `request_user_input` tool, when Codex puts a question to you.
`approval_policy` stays at its default, so Codex puts a command it flags to you at the terminal,
as one with `rm` and a force flag.

A layer extends the bundled configuration with `/etc/codex/config.toml`, with a file of rules in `/etc/codex/rules/`,
and with `/etc/codex/hooks.json`.
A plugin of yours copies them there in its `image/Dockerfile`. oshbx puts nothing in these places.

A layer overrides the bundled configuration by replacing `/etc/codex/managed_config.toml`
or `/etc/codex/requirements.toml` with a file that keeps the keys of oshbx and adds its own.
The layer runs the script of the fixed list after that, `sh /usr/local/lib/oshbx/mcp-list-codex`,
or the new file lacks the list.
The build reads both files back and fails on a key or a rule that Codex can't read.
A plugin that replaces one of the two files must sort after `codex` by name,
since a later layer replaces the file of an earlier one.

`/etc/codex/managed_config.toml` and `/etc/codex/requirements.toml` are the fixed list of MCP servers.
The first has the table of each server, and the second the `identity` that allows it.
Codex loads its MCP servers from that list alone.
A server in the `config.toml` of your host doesn't load.
A plugin adds one with a file in `/etc/codex/mcp/`, named after the server and in TOML.
The file has the keys of the table of that server: a `url`, or a `command` for a server of stdio.
Its `image/Dockerfile` copies the file and runs each script of the fixed list:

```dockerfile
COPY my-server.toml /etc/codex/mcp/my-server.toml
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
```

A plugin that sorts later by name replaces a server with the same filename.
`docker-mcp` adds `MCP_GATEWAY` to the list when it's on.

**A rule that asks goes through a plugin.**
`/etc/codex/ask/` has one file for each plugin, named after it, with tables `[[rules.prefix_rules]]` alone.
Each table has a `pattern` of tokens and the decision `prompt-user`.
A token is a word of the command: `pattern = [{ token = "gh" }, { token = "pr" }]`.
The plugin copies its file there and runs the `RUN` line of the MCP servers,
which writes the tables into `requirements.toml`.
There the rule asks each time, and the configuration of the host or of a project can't lift it.
A plugin that sorts later by name replaces a file of the same name.
`github` adds its rules when it's on.

## Notes for maintainers

The version is in `image/package.json`, and `image/package-lock.json` pins the integrity of each package.
`npm ci` installs the one that matches the build and skips the other.
`codex --version`, `codex doctor` and `codex app-server --print-startup-config --strict-config` ran on 0.179.0
for x86_64, on Alpine 3.25 and outside a sandbox.
The build runs the last one in the image.
The source of Codex reads `rules/*.rules` and `hooks.json` from the folder of the configuration of each layer,
which is where `/etc/codex/rules/` and `/etc/codex/hooks.json` come from.

The docs of Codex are the source of this page.
Some are the pages on [configuration basics](https://developers.openai.com/codex/config-basic)
and [advanced configuration](https://developers.openai.com/codex/config-advanced).
One is the page on [the configuration reference](https://developers.openai.com/codex/config-reference).
The rest are the pages on [authentication](https://developers.openai.com/codex/auth),
[sandbox and approvals](https://developers.openai.com/codex/security)
and [AGENTS.md](https://developers.openai.com/codex/guides/agents-md).
