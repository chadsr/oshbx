# `codex` harness

Codex as a harness of oshbx, with `oshbx codex`.
A harness is the plugin that runs the agent.

- **Registers** the command `codex`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/codex` with a `persist` line of its `plugin.conf`.
  It holds the sessions and the history of Codex. oshbx saves it on the machine at the end of a pull,
  under `<sandbox>.state/` in `~/.local/state/oshbx-sync/`, and a replacement sandbox gets it back.
  `oshbx prune --state` removes the saved state.
  The layer points `CODEX_HOME` there.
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

## What oshbx sets

`/etc/codex/managed_config.toml` and `/etc/codex/requirements.toml` belong to root,
and Codex reads them over the `config.toml` of the host that a push copies in.
The configuration of the host adds to them. oshbx sets these, and the files leave every other setting alone.

- **Freedom of the agent.**
  `sandbox_mode` is `danger-full-access` in `managed_config.toml`.
  Without it, each command would fail,
  because the sandbox of Codex needs a user namespace that the sandbox of OpenShell doesn't give.
- **What the sandbox needs to work.**
  `CODEX_HOME` is `readonly` in `/etc/profile.d/codex.sh`.
  Without it, the sessions would stay in the sandbox.
  `additional_developer_instructions` in `requirements.toml` holds `lib/oshbx/sandbox.AGENTS.md`,
  the instructions of oshbx for every agent.
  Without them, the agent wouldn't know how its work returns.
  The wrapper at `/usr/local/bin/codex` exports `CODEX_API_KEY` when `OPENAI_API_KEY` is there.
  Without it, Codex would ask you to sign in.
- **The pair for a pinned image.**
  `check_for_update_on_startup`, `analytics.enabled` and `feedback.enabled` are `false` in `managed_config.toml`,
  and `features.in_app_updates` is `false` in `requirements.toml`.
  Without them, Codex would try to reach the hosts of its update check and of its telemetry, which the policy blocks.
  `codex update` would try to replace a binary that the image pins.

## What it still asks

No setting of oshbx removes what Codex asks by itself.
That's the `request_user_input` tool, when Codex puts a question to you.
`approval_policy` stays at its default, so Codex puts a command it flags to you at the terminal,
as one with `rm` and a force flag.

## Extending and overriding

**A layer extends with** `/etc/codex/config.toml`, which Codex reads under the `config.toml` of the user,
with a file of rules in `/etc/codex/rules/`, and with `/etc/codex/hooks.json`.
A plugin of yours copies them there in its `image/Dockerfile`. oshbx puts nothing in these places.

**A layer overrides by** replacing `/etc/codex/managed_config.toml` or `/etc/codex/requirements.toml` with a file
that keeps the keys of oshbx and adds its own.
It runs the script of the fixed list after that, `sh /usr/local/lib/oshbx/mcp-list-codex`,
or the new file lacks the list.
The build reads both files back and fails on a key or a rule that Codex can't read.

**An MCP server goes through a plugin.**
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

The `RUN` line runs the script that writes the list.
A plugin that sorts later by name replaces a server of the same filename.
`docker-mcp` adds `MCP_GATEWAY` to the list when it's on.

**A rule that asks goes through a plugin.**
`/etc/codex/ask/` has one file for each plugin, named after it, with tables `[[rules.prefix_rules]]` alone.
Each table has a `pattern` of tokens and the decision `prompt-user`.
A token is a word of the command.
It is written `{ token = "<word>" }`, as in `pattern = [{ token = "gh" }, { token = "pr" }]`.
The plugin copies its file there and runs the `RUN` line of the MCP servers.
The script of the fixed list writes the tables into `requirements.toml`.
There the rule asks each time, and the configuration of the host or of a project can't lift it.
The layer of a plugin that replaces `requirements.toml` runs the script after that, as for the list.
A plugin that sorts later by name replaces a file of the same name.
`github` adds its rules when it's on.

Turn it on with `oshbx plugins enable codex docker pass openai`, then `oshbx setup`.
The `openai` plugin brings the profile.
The key is `openshell/OPENAI_API_KEY` in `pass`.
Codex sends the key as a Bearer token in the `authorization` header.
The [codex](https://chadsr.github.io/oshbx/plugins/codex.html) page of the docs has more.
