# `docker-mcp` plugin

Brings the tools of a Docker MCP Gateway on the host to the agent, with the token kept by OpenShell.

- **Needs on the host** a Docker MCP Gateway that listens on port 8811, with a token or with `--allow-unauthenticated`,
  and `curl` for `oshbx diagnose`.
- **Needs in the sandbox** the harness alone, which connects to `host.openshell.internal` on port 8811.
- **Declares** in `plugin.conf` a mount, two instruction lines and a check of `oshbx diagnose`,
  and brings the profile `mcp-gateway` and a layer.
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

To set another number, write a drop-in layer, as [Drop-ins](../writing-a-plugin.md#drop-ins) says.
Use `~/.config/oshbx/plugins/docker-mcp.d/image/` with the file changed.
Its `Dockerfile` starts with `ARG BASE` and `FROM ${BASE}`.
It copies the file with `USER root` to where the `Dockerfile` of the plugin does, and ends with `USER 1000`.

## The instruction line

`plugin.conf` holds two `instruct` lines,
and the image of each harness delivers them to the agent in `oshbx-instructions.md`:

```text
Save the files that an MCP tool gives you under /mnt/mcp-downloads.
The user can't open /mnt/mcp-downloads: to show them a file, copy it into the checkout.
```

The agent then finds the files that a tool of the gateway saves, and knows that you can't read them there.
The lines go with the plugin: they come when it is turned on and go when it is turned off.
To end them, write a drop-in, `docker-mcp.d/10-no-instruct.conf`, with the line `instruct` alone.
To add one of your own, write `docker-mcp.d/20-mine.conf` with an `instruct` line.
[Drop-ins](../writing-a-plugin.md#drop-ins) says more.

## The tools of the gateway itself

The gateway adds tools to itself, and the profile has no rule against them:
`oshbx plugins wants docker-mcp` says `mcp: every tool` under `profile mcp-gateway`.
The tools are `mcp-find`, `mcp-add`, `mcp-remove`, `code-mode`, `mcp-exec`, `mcp-config-set`, `mcp-create-profile`,
`mcp-activate-profile` and `find-tools`.
With them the agent starts containers, since a tool such as `mcp-add` runs a container image.
The gateway has a switch of its own for most of them:
start it with `docker mcp feature disable dynamic-tools` and the gateway lists none of them.

To deny the nine tools whatever the gateway lists,
write `docker-mcp.d/gateway-tools.yaml` in the `plugins` directory of the oshbx config.
A `*.yaml` file there holds entries that go under `network_policies:`, written as a plain YAML mapping.
Each key starts at column 0, and oshbx joins them to the network rules of the sandbox after the ones of the plugin.
OpenShell refuses a call that a deny rule matches, whatever the profile allows:

```yaml
docker_mcp_gateway_tools:
  name: The tools the gateway adds to itself
  binaries:
    - path: /usr/local/bin/claude
    - path: /usr/local/bin/codex
    - path: /usr/local/bin/opencode
  endpoints:
    - host: host.openshell.internal
      port: 8811
      path: /mcp
      protocol: mcp
      enforcement: enforce
      mcp:
        allow_all_known_mcp_methods: true
        versions: ['2025-03-26', '2025-06-18', '2025-11-25', '2026-07-28']
      deny_rules:
        - method: tools/call
          tool: {any: [mcp-find, mcp-add, mcp-remove, code-mode, mcp-exec, mcp-config-set, mcp-create-profile, mcp-activate-profile, find-tools]}
```

The entry gives the endpoint as `profile.yaml` does, with the same host and port, the same path, the same protocol,
enforcement and revisions.
The binaries of the entry go in as `path` lines, without `allowed_ips`.
OpenShell applies a deny rule to the binaries the entry lists, and a change of the profile needs a change of the entry.
After you copy the entry, compare it with the profile when a new oshbx changes the profile.

The drop-in turns on with the plugin and goes off with it, and you don't need a plugin of your own.

## An allowlist of your own

The profile lets every tool of the gateway through.
To let some tools through alone, put a `profile.yaml` into the drop-in directory of the plugin,
`~/.config/oshbx/plugins/docker-mcp.d/profile.yaml`.
The content is the plugin's own with a `rules` entry added to the endpoint:

```yaml
    rules:
      - allow: {tool: {any: [web_search_exa, web_fetch_exa]}}
```

Then OpenShell lets the calls of those tools through alone.
The drop-in is the profile of `docker-mcp` in place of its own, read whole and merged with nothing.
It no longer follows the bundled plugin: when a new oshbx changes the profile, compare it with yours.
`oshbx plugins enable docker-mcp` asks for your trust in the drop-ins.

A copy of the directory of the plugin into `~/.config/oshbx/plugins/docker-mcp/`,
with the same entry in its `profile.yaml`, works too.

> [!CAUTION]
> With the profile as it comes, the agent can call the management tools of the gateway, which start containers.
> Deny them with the drop-in above, or add an allowlist.

## Turn it off

```sh
oshbx plugins disable docker-mcp
```

That removes the provider `mcp-gateway` and its profile from OpenShell, with the token the provider kept.
The mount and the instruction lines go with the plugin.
The next session replaces the sandbox without the provider, and `oshbx rebuild` does at once.
From then on a sandbox can't connect to the gateway.
The fixed list remains in the image without `MCP_GATEWAY`, since it belongs to the harness plugins.

## The gateway is down

`oshbx diagnose` asks `http://127.0.0.1:8811/health`.
When that line says `FAIL`, the gateway is down.
Run it with `--transport streaming --port 8811`, the port its profile names,
and with `--allow-unauthenticated` when no token is in the store.

Read these two facts of the gateway before you run it:

- It listens on every interface of the host unless `--host` says otherwise.
  A machine on the same network can call it.
  The token matters: run it with one.
- When `MCP_GATEWAY_AUTH_TOKEN` isn't set, it makes a token and logs it.
  Read it in the log of the gateway and store it for the plugin:

```sh
pass insert openshell/MCP_GATEWAY_AUTH_TOKEN
```

The line can say `ok` while a session reports the server as unavailable.
The token in the store is then probably the wrong one for the gateway, which answers `401` to it.
