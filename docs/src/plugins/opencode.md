# OpenCode

OpenCode as an agent of oshbx, run with `oshbx opencode`.

- **Registers** the command `opencode`, which a session runs in the sandbox.
- **Persists** `<sandbox>-data` at `/sandbox/.local/share/opencode`,
  `<sandbox>-state` at `/sandbox/.local/state/opencode` and `<sandbox>-plan` at `/sandbox/.opencode/plan`.
  They hold the sessions and the prompt history of OpenCode, along with its plans.
  A replacement sandbox mounts the three volumes again.
- **Copies in** at every push, into `/sandbox/.config/opencode`,
  each of these entries of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists.
  The entries are `AGENTS.md`, `agents`, `cli.json`, `commands`, `dcp.jsonc`, and `opencode.jsonc`.
  The layer follows links.
- **Removes** what the agent may have planted in their place, before the copy and on every push.
  That's `/sandbox/.config/opencode`, every entry of `/sandbox/.opencode` but `plan`, `/sandbox/opencode.json`,
  `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`, `/sandbox/CLAUDE.md`, and `/sandbox/.claude`.

## The layer

The layer adds the `opencode` binary, copied from the image upstream publishes, `ghcr.io/anomalyco/opencode`,
pinned by digest.
It adds `/etc/opencode`, which belongs to root.
A tool that OpenCode runs, such as node for an MCP server, comes from a layer of your own.

**This agent runs on the alpine base**, the one oshbx bundles.
On a base of your own built on glibc, the build of the layer stops and names the base.
Bring a layer of your own with the glibc build of the release instead.

## The configuration of the sandbox

Every run of OpenCode in the image reads `/etc/opencode/opencode.jsonc` before the configuration of the user.
`opencode debug config` lists the sources.
It points at the instructions file.
It lets the agent read outside the checkout, where the plugins mount what they bring,
and denies the agent every MCP server.
It has no provider and no MCP server.
Both appear as comments in it, for a layer to copy into `/etc/opencode/opencode.json`.
The layer also appends the server's `mcp.use` allow to the `policies` of this file, and nowhere else.

It also turns off the self-updater of OpenCode.
An update belongs in a new layer.

The copy goes in unchanged from the host.
Keep keys out of it and declare a variable instead, as the provider plugins do.

`/etc/opencode/sandbox.AGENTS.md` holds `lib/oshbx/sandbox.AGENTS.md`, the instructions of oshbx for every agent.
The file under `image/` links to it, and the build follows links.
They tell the agent what it can't do.
It works in a snapshot, whose work returns through a git merge.

## The network

`network.yaml` names what OpenCode itself reaches.
That's `models.opencode.ai`, and the registries it installs the packages of its MCP servers and plugins from.

This file doesn't list any host of the models.
A provider profile of OpenShell names it, for the binaries that may connect to it.
Add `/usr/local/bin/opencode` to the `binaries` of your profile,
as the `profile.yaml` of a bundled provider plugin shows.

## Customizing

Keep your personal tools, `/etc/opencode/opencode.json`, appends to `sandbox.AGENTS.md`,
the `mcp.use` allow in `/etc/opencode/opencode.jsonc`, and extra `network.yaml` hosts in a separate plugin.
Name it `~/.config/oshbx/plugins/local/`, with no `plugin.sh`.
Then `agents/opencode` can stay symlinked to upstream.

## Notes for maintainers

Upstream builds the binary of `ghcr.io/anomalyco/opencode` for musl, which limits this agent to the alpine base.
The layer installs the binary alone.
The plugin package stays out, as do the toolchain and node.
