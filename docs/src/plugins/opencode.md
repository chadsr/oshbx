# `opencode` plugin

OpenCode as a harness of oshbx, with `oshbx opencode`.
A harness is the plugin that runs the agent.

- **Registers** the command `opencode`, which a session runs in the sandbox.
- **Persists** `/sandbox/.local/share/opencode`,
  `/sandbox/.local/state/opencode` and `/sandbox/.opencode/plan` with a `persist` line of its `plugin.conf`.
  They hold the sessions and the prompt history of OpenCode,
  along with its plans. oshbx saves them on the machine as [saved state](../configuration.md#saved-state).
- **Copies in** at every push, into `/sandbox/.config/opencode`, each of `AGENTS.md`, `agents`, `cli.json`, `commands`,
  `dcp.jsonc`, and `opencode.jsonc` of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists.
  The layer follows links.
- **Removes** what the agent may have planted in their place before the copy of every push.
  That's `/sandbox/.config/opencode`, every entry of `/sandbox/.opencode` but `plan`, `/sandbox/opencode.json`,
  `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`, `/sandbox/CLAUDE.md`, and `/sandbox/.claude`.

## The layer

The layer adds the `opencode` binary, copied from the image upstream publishes, `ghcr.io/anomalyco/opencode`,
pinned by digest.
It adds `/etc/opencode`, which belongs to root.
A tool that OpenCode runs, such as node for an MCP server, comes from a layer of your own.

**This harness runs on the alpine base**, the one oshbx bundles: upstream builds the binary for musl alone.
On a base of your own built on glibc, the build of the layer stops and names the base.
Bring a layer of your own with the glibc build of the release instead.

## The configuration of the sandbox

Every run of OpenCode in the image reads `/etc/opencode/opencode.jsonc` over the configuration of the host
that a push copies in.
`opencode debug config` lists the sources.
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
  An update belongs in a new layer.
  OpenCode has no telemetry to turn off.
  It exports OpenTelemetry when `OTEL_EXPORTER_OTLP_ENDPOINT` has a value, and nothing gives it one.

The file has no provider and no MCP server.
Both appear as comments in it, for a layer to copy into `/etc/opencode/opencode.json`.

No setting of oshbx removes what OpenCode asks by itself.
That's the `question` tool, which puts its own question to you, and the prompt before the first web search.

The copy goes in unchanged from the host.
Keep keys out of it and declare a variable instead, as the provider plugins do.

`/etc/opencode/sandbox.AGENTS.md` holds `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent.
The file under `image/` links to it, and the build follows links.
They tell the agent what it can't do.
It works in a snapshot, whose work returns through a git merge.

## The network

`network.yaml` names what OpenCode itself reaches.
That's `models.opencode.ai`, and the registries it installs the packages of its MCP servers and plugins from.

`network.yaml` doesn't list the host of the models.
A provider profile of OpenShell names it, for the binaries that may connect to it.
Add `/usr/local/bin/opencode` to the `binaries` of your profile,
as the `profile.yaml` of a bundled provider plugin shows.

## Customizing

A layer can add to the bundled configuration of OpenCode.
It puts `agents/`, `commands`, `skills/` and `plugins/` under `/etc/opencode`.
A layer can also override all of it.
It does so when it replaces `/etc/opencode/opencode.jsonc`.
Both ways are fine to use.

Keep your personal tools, appends to `sandbox.AGENTS.md`
and extra `network.yaml` hosts out of the directory of the plugin.
An instruction line of yours is an `instruct` line in a conf drop-in, `~/.config/oshbx/plugins/opencode.d/10-mine.conf`.
The layer of `opencode` delivers it to the agent after the text of oshbx.
A network rule goes into a `*.yaml` drop-in of the same directory.
For a tool of yours, write a plugin of your own beside `opencode`,
whose `image/Dockerfile` copies each file where it belongs.
Then `plugins/opencode` can stay a link to upstream, or a copy that follows it.
Put `opencode` and your plugin both in `plugins=` in `config`.

`/etc/opencode/opencode.json` is the fixed list of MCP servers.
OpenCode loads its MCP servers from that list alone.
A server in the `opencode.jsonc` of your host or of a project doesn't load.
A plugin adds one with a file in `/etc/opencode/mcp/`, named after the server,
and a `RUN` line in its `image/Dockerfile`:

```dockerfile
COPY my-server.json /etc/opencode/mcp/my-server.json
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
```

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
