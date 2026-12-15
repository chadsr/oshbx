# opencode

OpenCode, as an agent of oshbx: `oshbx opencode`.

- **Registers:** the command `opencode`, which a session runs in the sandbox.
- **Persists:** `<sandbox>-data` at `/sandbox/.local/share/opencode`
  and `<sandbox>-state` at `/sandbox/.local/state/opencode`.
  They hold its sessions and its prompt history, which a replacement sandbox keeps.
- **Copies in:** at every push, into `/sandbox/.config/opencode`,
  each of these entries of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists: `AGENTS.md`, `agents`,
  `cli.json`, `commands`, `dcp.jsonc` and `opencode.jsonc`.
  Links are followed.
- **Removes:** before that, at every push, what the agent may have planted in their place: `/sandbox/.config/opencode`,
  `/sandbox/.opencode`, `/sandbox/opencode.json`, `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`,
  `/sandbox/CLAUDE.md` and `/sandbox/.claude`.

## The layer

The layer adds the `opencode` binary, copied from the image upstream publishes, `ghcr.io/anomalyco/opencode`,
pinned by digest.
It adds `/etc/opencode`, which belongs to root.
It installs nothing else: no plugin package, no toolchain, no node.
A tool that OpenCode runs, such as node for an MCP server, comes from a layer of your own.

**The binary of that image is built for musl**, so this agent runs on the alpine base, the one oshbx ships.
On a base of your own built on glibc the build of the layer stops and names the base:
bring a layer of your own with the glibc build of the release instead.

## The configuration of the sandbox

`/etc/opencode/opencode.jsonc` is a source of every run of OpenCode in the image,
read before the configuration of the user (`opencode debug config` lists the sources).
It names the instructions file, lets the agent read outside the checkout
(where the plugins mount what they bring), and denies the agent every MCP server.
It holds no provider and no MCP server: both are comments in it, for a layer to copy into `/etc/opencode/opencode.json`.
The layer also appends the server's `mcp.use` allow to the `policies` of this file: OpenCode ignores it anywhere else.

It turns off the self-updater of OpenCode: the binary is not updated from inside the sandbox,
and an update belongs in a new layer.

The copy that goes in is the file of the host as it is.
Keep keys out of it: name a variable instead, as the examples do.

`/etc/opencode/sandbox.AGENTS.md` tells the agent what it works in: that work returns through a git merge
(commit on the branch it started from, or leave the edits uncommitted),
that the checkout is a snapshot, and what it cannot do.
The file under `image/` is a link to `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent;
the build follows links.

## The network

`network.yaml` names what OpenCode itself reaches: `models.opencode.ai`,
and the registries it installs the packages of its MCP servers and plugins from.

The host of the models is not here.
A provider profile of OpenShell names it, for the binaries that may reach it:
add `/usr/local/bin/opencode` to the `binaries` of your profile, as `examples/profiles/<provider>.yaml` shows.

## Customizing

Layer personal tools, `/etc/opencode/opencode.json`, `sandbox.AGENTS.md` appends,
the `mcp.use` allow in `/etc/opencode/opencode.jsonc`, and extra `network.yaml` hosts in a separate plugin
(for example `~/.config/oshbx/plugins/local/`, no `plugin.sh` needed)
so `agents/opencode` can stay symlinked to upstream.
