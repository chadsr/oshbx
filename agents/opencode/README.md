# Opencode

OpenCode, as an agent of oshbx: `oshbx opencode`.

- **Registers:** the command `opencode`, which a session runs in the sandbox.
- **Persists:** `<sandbox>-data` at `/sandbox/.local/share/opencode`,
  `<sandbox>-state` at `/sandbox/.local/state/opencode` and `<sandbox>-plan` at `/sandbox/.opencode/plan`.
  They hold the sessions and the prompt history of OpenCode, along with its plans.
  A replacement sandbox mounts the three volumes again.
- **Copies in:** at every push, into `/sandbox/.config/opencode`,
  each of these entries of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists: `AGENTS.md`, `agents`,
  `cli.json`, `commands`, `dcp.jsonc` and `opencode.jsonc`.
  The layer follows links.
- **Removes:** what the agent may have planted in their place, before that and at every push:
  `/sandbox/.config/opencode`, every entry of `/sandbox/.opencode` but `plan`, `/sandbox/opencode.json`,
  `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`, `/sandbox/CLAUDE.md` and `/sandbox/.claude`.

## The layer

The layer adds the `opencode` binary, copied from the image upstream publishes, `ghcr.io/anomalyco/opencode`,
pinned by digest.
It adds `/etc/opencode`, which belongs to root.
It installs nothing else.
The plugin package stays out, as do the toolchain and node.
A tool that OpenCode runs, such as node for an MCP server, comes from a layer of your own.

**Upstream builds the binary of that image for musl**, so this agent runs on the alpine base, the one oshbx bundles.
On a base of your own built on glibc the build of the layer stops and names the base:
bring a layer of your own with the glibc build of the release instead.

## The configuration of the sandbox

`/etc/opencode/opencode.jsonc` is a source of every run of OpenCode in the image,
read before the configuration of the user (`opencode debug config` lists the sources).
It points at the instructions file.
It lets the agent read outside the checkout
(where the plugins mount what they bring), and it denies the agent every MCP server.
It has no provider and no MCP server: both are comments in it, for a layer to copy into `/etc/opencode/opencode.json`.
The layer also appends the server's `mcp.use` allow to the `policies` of this file,
because OpenCode ignores it anywhere else.

It turns off the self-updater of OpenCode: the binary isn't updated from inside the sandbox,
and an update belongs in a new layer.

The copy that goes in is the file of the host as it's.
Keep keys out of it and declare a variable instead, as the examples do.

`/etc/opencode/sandbox.AGENTS.md` tells the agent what it works in.
Work returns through a git merge: commit on the branch it started from, or leave the edits uncommitted.
The checkout is a snapshot.
The file also says what the agent can't do.
The file under `image/` is a link to `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent.
The build follows links.

## The network

`network.yaml` names what OpenCode itself reaches: `models.opencode.ai`,
and the registries it installs the packages of its MCP servers and plugins from.

The host of the models isn't here.
A provider profile of OpenShell names it, for the binaries that may connect to it:
add `/usr/local/bin/opencode` to the `binaries` of your profile, as `examples/profiles/<provider>.yaml` shows.

## Customizing

Layer personal tools, `/etc/opencode/opencode.json`, `sandbox.AGENTS.md` appends,
the `mcp.use` allow in `/etc/opencode/opencode.jsonc`, and extra `network.yaml` hosts in a separate plugin
(say `~/.config/oshbx/plugins/local/`, with no `plugin.sh` needed) so `agents/opencode` can stay symlinked to upstream.
