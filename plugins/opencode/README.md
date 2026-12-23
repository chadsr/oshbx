# `opencode` harness

OpenCode as a harness of oshbx, with `oshbx opencode`.
A harness is the plugin that runs the agent.

- **Registers** the command `opencode`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/opencode`,
  `/sandbox/.local/state/opencode` and `/sandbox/.opencode/plan` with a `persist` line of its `plugin.conf`.
  They hold the sessions, the prompt history
  and the plans of OpenCode. oshbx saves them on the machine at the end of a pull,
  under `<sandbox>.state/` in `~/.local/state/oshbx-sync/`, and a replacement sandbox gets them back.
  `oshbx prune --state` removes the saved state.
- **Copies in** at every push, into `/sandbox/.config/opencode`, each of `AGENTS.md`, `agents`, `cli.json`, `commands`,
  `dcp.jsonc`, and `opencode.jsonc` of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists.
  The layer follows links.
- **Removes** what the agent may have planted in their place before the copy of every push.
  That's `/sandbox/.config/opencode`, every entry of `/sandbox/.opencode` but `plan`, `/sandbox/opencode.json`,
  `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`, `/sandbox/CLAUDE.md`, and `/sandbox/.claude`.

The copy goes in unchanged from the host.
Keep keys out of it and declare a variable instead, as the provider plugins do.

## What oshbx sets

`/etc/opencode/opencode.jsonc` belongs to root,
and OpenCode reads it over the configuration of the host that a push copies in.
The configuration of the host adds to it. oshbx sets these, and the file leaves every other setting alone.

- **Freedom of the agent.**
  The permissions allow reading `*.env` and `*.env.*`.
  Without them, OpenCode asks before a `.env` file that `--with` sends in.
  One allows `external_directory` on every path: the policy of the sandbox alone limits where the agent works.
  Without it, a rule of the host that asks outside the project asks before `/tmp` and the home directory.
  It asks the same before every other path outside the checkout.
- **What the sandbox needs to work.**
  `instructions` names `/etc/opencode/sandbox.AGENTS.md`.
  Without it, the agent wouldn't know how its work returns.
- **The pair for a pinned image.**
  `OPENCODE_DISABLE_AUTOUPDATE=1` turns the self-updater off.
  It's `readonly` in `/etc/profile.d/opencode.sh`.
  Without it, OpenCode would try to replace a binary that the image pins.
  OpenCode has no telemetry to turn off.
  It exports OpenTelemetry when `OTEL_EXPORTER_OTLP_ENDPOINT` has a value, and nothing gives it one.

## What it still asks

No setting of oshbx removes what OpenCode asks by itself.
That's the `question` tool, which puts its own question to you, and the prompt before the first web search.

## Extending and overriding

**A layer extends with** `agents/`, `commands/`, `skills/` and `plugins/` under `/etc/opencode`.
A plugin of yours copies them there in its `image/Dockerfile`. oshbx puts nothing in these places.

**A layer overrides by** replacing `/etc/opencode/opencode.jsonc`.
A plugin of yours does that in its `image/Dockerfile`.
Other settings go in a copy of that file.

**An MCP server goes through a plugin.**
`/etc/opencode/opencode.json` is the fixed list of MCP servers.
OpenCode loads its MCP servers from that list alone.
A server in the `opencode.jsonc` of your host or of a project doesn't load.
A plugin adds one with a file in `/etc/opencode/mcp/`, named after the server,
and a `RUN` line in its `image/Dockerfile`:

```dockerfile
COPY my-server.json /etc/opencode/mcp/my-server.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
```

The `RUN` line runs the script that writes the list.
A plugin that sorts later by name replaces a server of the same filename.
`docker-mcp` adds `MCP_GATEWAY` to the list when it's on.

**A rule that asks goes through a plugin.**
`/etc/opencode/ask/` has one file for each plugin, named after it, with an array of statements of policy.
Each statement has the action `experimental.tool.auto` and the effect `deny`.
The script of the fixed list writes them into `opencode.json`,
where a statement that asks does so each time and a project can't lift it.
A plugin copies its file there and runs the `RUN` line of the MCP servers.
One that sorts later by name replaces a file of the same name.
`github` adds its rules when it's on.

Turn it on with `oshbx plugins enable opencode docker pass` and a provider plugin such as `openai`, then `oshbx setup`.
The provider plugin brings the profile, which holds the name of the key that the agent needs.
The [opencode](https://chadsr.github.io/oshbx/plugins/opencode.html) page of the docs has more.
