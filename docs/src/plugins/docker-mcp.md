# `docker-mcp` plugin

Brings the tools of a Docker MCP Gateway on the host to the agent, with the token kept by OpenShell.

- **Needs on the host** a Docker MCP Gateway that listens on port 8811, with a token or with `--allow-unauthenticated`,
  and `curl` for `oshbx diagnose`.
- **Needs in the sandbox** the harness alone, which connects to `host.openshell.internal` on port 8811.
- **Declares** the profile `mcp-gateway`, a layer, and the `diagnose` hook.
  It mounts the volume `docker-mcp-downloads` at `/mnt/mcp-downloads`, read-only.
  A mount needs `allow_driver_config = true` in `gateway.toml`, which [Volumes](../configuration.md#volumes) explains.
  What the agent reads there can leave the sandbox with its [saved state](../configuration.md#saved-state),
  when it copies a file into a directory that a harness persists.

## The profile

`profile.yaml` gives `MCP_GATEWAY_AUTH_TOKEN` to `/usr/local/bin/claude`,
`/usr/local/bin/codex` and `/usr/local/bin/opencode`, as `auth_style: bearer` for the `authorization` header,
at `host.openshell.internal` on port 8811.
The endpoint lets every tool of the gateway through, in every MCP revision that OpenShell knows.
The profile has no allowlist and no denylist.

The value goes to OpenShell, which keeps it and hands the agent a placeholder.
It never enters a sandbox.
Other processes can't connect to the gateway.

## Set a credential

The credential is optional.
When no plugin has the value, `oshbx setup` goes on, for a gateway that runs without auth.

Each credential plugin keeps the entry under the name of the variable, as the page of the plugin says.
With [pass](pass.md):

```sh
pass insert openshell/MCP_GATEWAY_AUTH_TOKEN
```

## The fixed list

Each harness loads its MCP servers from its fixed list alone, and the layer adds `MCP_GATEWAY` to the list of each.
The server is at `http://host.openshell.internal:8811/mcp`.
An MCP server in the configuration of your host or of a project doesn't load.
The pages of [opencode](opencode.md), [claude](claude.md) and [codex](codex.md) say where each list is.

To add a server of your own, [write a plugin](../writing-a-plugin.md) in the `plugins` directory of the oshbx config.
Its `image/Dockerfile` copies the definition of the server for each harness into the directory of its fixed list,
and runs the scripts that write the lists:

```dockerfile
ARG BASE
FROM ${BASE}
USER root
COPY my-server.opencode.json /etc/opencode/mcp/my-server.json
COPY my-server.claude.json /etc/claude-code/mcp/my-server.json
COPY my-server.codex.toml /etc/codex/mcp/my-server.toml
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
USER 1000
```

The page of each harness says what goes in the file of that harness.

## The limit of a call

A call of a tool of `MCP_GATEWAY` ends after 300 seconds, also when the gateway is down or stuck.
Without a limit, OpenCode and Claude Code can wait for hours on one call, and the agent waits with it.

| Harness | File under `image/` | The limit |
| --- | --- | --- |
| OpenCode | `MCP_GATEWAY.opencode.json` | `"timeout": { "execution": 300000 }` |
| Claude Code | `MCP_GATEWAY.claude.json` | `"timeout": 300000` |
| Codex | `MCP_GATEWAY.codex.toml` | `tool_timeout_sec = 300` |

A file of JSON gives the limit in milliseconds, and the file of Codex in seconds.

To set another number, do as `An allowlist of your own` shows:
copy its directory to `~/.config/oshbx/plugins/docker-mcp/`, and change the number in the three files under `image/`.

## The instruction line

Add this line to the instruction file of your harness.
The agent then finds the files that a tool of the gateway saves:

```text
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
```

## An allowlist of your own

The profile lets every tool of the gateway through.
To let a few tools through alone, copy its directory to `~/.config/oshbx/plugins/docker-mcp/`
and add a `rules` entry to the endpoint in `profile.yaml` of the copy.
The copy takes the place of the bundled plugin, so there is nothing to turn off:

```yaml
    rules:
      - allow: {tool: {any: [web_search_exa, web_fetch_exa]}}
```

Then OpenShell lets the calls of those tools through alone.

> [!CAUTION]
> With the profile as it comes, the agent can call the management tools of the gateway, which start containers.
> Add an allowlist when that's too much.

## Turn it off

Run these two commands:

```sh
oshbx plugins disable docker-mcp
oshbx setup
```

The next session replaces the sandbox without the provider, and `oshbx rebuild` does at once.
From then on a sandbox can't connect to the gateway.
The fixed list stays in the image without `MCP_GATEWAY`, since it belongs to the harness plugins.
OpenShell keeps the provider `mcp-gateway` and its token.
Removing the provider in OpenShell drops the token too.

## The gateway is down

`oshbx diagnose` asks `http://127.0.0.1:8811/health`.
When that line says `FAIL`, the gateway is down.
Run it with `--transport streaming --port 8811`, and with `--allow-unauthenticated` when no token is in the store.

When the line says `ok` and a session reports the server as unavailable,
the token in the store is probably the wrong one for the gateway: the gateway answers `401` to it.
