# Design

## Context

Motivation is in proposal.md.
Requirements are in `specs/bundled-plugins/spec.md`, `specs/bundled-harnesses/spec.md` and `specs/setup/spec.md`.

Constraints on the approach:

- **No lock today.**
  `plugins/opencode/image/opencode.jsonc` has no `policies`,
  and the docs of OpenCode say of a policy that when nothing matches, the action is allowed.
  An agent that writes `~/.config/opencode/opencode.json` adds a server for its next session.
  While `/etc/claude-code/managed-mcp.json` is absent, Claude Code takes servers from `.mcp.json`, `~/.claude.json`,
  plugins and `--mcp-config`.
- **What each harness offers for a fixed list.**
  Claude Code 2.1.347 reads `/etc/claude-code/managed-mcp.json`, in the format of a `.mcp.json`,
  and with that file present it loads its servers alone.
  OpenCode 2.5.1 evaluates the `policies` of `/etc/opencode` over every other configuration:
  `mcp.use` with `deny` on `*` and `allow` on a name leaves that server alone,
  and a denied server is removed however it was configured.
  Codex 0.179.0 has `[mcp_servers.<name>] identity = { url = … }` in `/etc/codex/requirements.toml`: its docs say so,
  and its source matches a server by URL or by command.
  The binary reads three files under `/etc/codex`, and each is TOML: `config.toml`,
  `managed_config.toml` and `requirements.toml`.
  Its plugins are stored under `CODEX_HOME`, the directory of the agent.
  One of them can bring a server in a `.mcp.json`.
  A directory of definitions needs a script in each of the three.
- **Layer order.**
  Every layer builds from the base in name order, `claude`, `codex`, `docker-mcp`, …, `opencode`,
  each from its own `image/` directory.
  A layer finds the base image and the files of the layers before it.
- **The groups.**
  `plugin_group` of `lib/oshbx/plugin.sh` says `harness` of a plugin whose `plugin.sh` calls `oshbx_harness`,
  and `plugins_of harness` lists them in name order.
- **The commands that list servers.**
  `claude mcp list` prints its decision without connecting.
  `opencode mcp list` reads an empty registry in a location it hasn't seen, and the first call can print an empty list
  (issue #54192 of OpenCode).
  `codex mcp list` runs offline, before any login.
- **One credential hook.**
  `The credential hook` of `setup` makes `oshbx setup` ask one plugin, the default credential plugin,
  for every variable of every profile.
  `credential VAR` returns 0 with the value, 1 when the plugin gives none,
  2 after the hook's own error and 3 on any other status.
  `profile_vars` reads `env_vars` and ignores `required`.
  A plugin that defines `<name>_credential` belongs to the `credential` group
  (`Groups` of `plugin-api`) and competes for the default.
- **Shadowing.**
  A real directory in the plugins folder of the oshbx config shadows the bundled plugin of the same name.
- **OpenShell and MCP.**
  `mcp.allow_all_known_mcp_methods` allows the core methods of the revision of each request.
  `mcp.versions` omitted means `2025-11-25` alone,
  a request with no `MCP-Protocol-Version` header counts as `2025-03-26`, and a revision not listed gets 403.
- **The gateway.**
  Auth is its default, with the token of `MCP_GATEWAY_AUTH_TOKEN`.
  With `--allow-unauthenticated` the gateway runs without auth middleware, and any bearer header passes.
  `/health` is never authenticated.
  HTTP needs `--transport streaming --port N`.

## Goals / Non-Goals

**Goals:**

- The agent can't add an MCP server to any bundled harness, whatever it writes in the sandbox.
- Any number of plugins compose the list at build time,
  and a plugin of the user adds a server the way a bundled one does.
- One test proves it for every harness, and fails when a harness is missing from it.
- One fragment of the server per harness, whatever the layer order.
- No credential hook, token file or service in the plugin.
- A user narrows or widens the profile in a copy of the plugin, without a change to oshbx.

**Non-Goals:**

- The hardening of plugins, skills, agents, instructions or updates.
  Decision 7 collects what an audit found, for another change.
- More on the plugin of Codex than its fixed list.
- A change to the credential plugins.
- Running the gateway, or making its token.

## Decisions

### 1. A fragment for each harness, and a script in each harness plugin

Each harness plugin holds `image/mcp-list`, and its `Dockerfile` installs and runs it:

```dockerfile
COPY mcp-list /usr/local/lib/oshbx/mcp-list-opencode
RUN sh /usr/local/lib/oshbx/mcp-list-opencode
```

The script of OpenCode, `plugins/opencode/image/mcp-list`:

```sh
#!/bin/sh
# Writes the fixed list of MCP servers of OpenCode out of /etc/opencode/mcp: one file for each server.
set -eu
out=/etc/opencode/opencode.json
mkdir -p /etc/opencode/mcp
servers=''
policies='{"action":"mcp.use","effect":"deny","resource":"*"}'
for f in /etc/opencode/mcp/*.json; do
  [ -f "$f" ] || continue
  # A fragment that isn't a JSON object makes the file unreadable, and the deny with it.
  case "$(tr -d '[:space:]' <"$f")" in '{'*'}') ;; *) echo "ERROR: $f is not a JSON object" >&2; exit 1 ;; esac
  name="${f##*/}"
  name="${name%.json}"
  servers="$servers\"$name\":$(cat "$f"),"
  policies="$policies,{\"action\":\"mcp.use\",\"effect\":\"allow\",\"resource\":\"$name\"}"
done
printf '{"mcp":{"servers":{%s}},"policies":[%s]}\n' "${servers%,}" "$policies" >"$out"
```

The script of Claude Code, `plugins/claude/image/mcp-list`, is the same without the policies:

```sh
printf '{"mcpServers":{%s}}\n' "${servers%,}" >"$out"
```

Each script makes the directory of the fragments, so that the directory is in the image with no plugin.
`policies` is a key of the top level, beside `mcp`.
The deny starts the array, which keeps the file valid JSON with no server.

The script of Codex, `plugins/codex/image/mcp-list`, writes TOML into two files:

```sh
#!/bin/sh
# Writes the fixed list of MCP servers of Codex out of /etc/codex/mcp: one file for each server.
set -eu
defs=/etc/codex/managed_config.toml
list=/etc/codex/requirements.toml
mkdir -p /etc/codex/mcp
# The part of an earlier run goes first. A table comes last in TOML, and the script writes its part there.
strip() {
  awk '/^\[mcp_servers/ { skip = 1; next }
    /^\[/ { skip = 0 } /^mcp_servers|^# The fixed list of MCP servers$/ { next } !skip' "$1"
}
tables=''
allows=''
for f in /etc/codex/mcp/*.toml; do
  [ -f "$f" ] || continue
  name="${f##*/}"
  name="${name%.toml}"
  url=$(sed -n 's/^url[[:space:]]*=[[:space:]]*"\([^"]*\)".*$/\1/p' "$f")
  cmd=$(sed -n 's/^command[[:space:]]*=[[:space:]]*"\([^"]*\)".*$/\1/p' "$f")
  # The list allows a server by its URL or, for stdio, by its command.
  if [ "$url" != "" ]; then
    identity="identity = { url = \"$url\" }"
  elif [ "$cmd" != "" ]; then
    identity="identity = { command = \"$cmd\" }"
  else
    echo "ERROR: $f has neither a url nor a command" >&2
    exit 1
  fi
  # The name is a quoted key, so that a dot in it stays in it.
  tables="$tables
[mcp_servers.\"$name\"]
$(cat "$f")
"
  allows="$allows
[mcp_servers.\"$name\"]
$identity
"
done
base=$(strip "$defs")
printf '%s\n# The fixed list of MCP servers\n%s' "$base" "$tables" >"$defs"
base=$(strip "$list")
printf '%s\n# The fixed list of MCP servers\n%s' "$base" "${allows:-[mcp_servers]
}" >"$list"
```

The `Dockerfile` of Codex installs and runs it after the `RUN` that writes `requirements.toml`,
and before the `RUN` that reads the configuration back:

```dockerfile
COPY mcp-list /usr/local/lib/oshbx/mcp-list-codex
RUN sh /usr/local/lib/oshbx/mcp-list-codex
```

The layer of `docker-mcp` copies one fragment into each directory and runs the scripts it finds:

```dockerfile
# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE
FROM ${BASE}
USER root
# One fragment for each harness. The file name is the name of the server.
COPY MCP_GATEWAY.opencode.json /etc/opencode/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.claude.json /etc/claude-code/mcp/MCP_GATEWAY.json
COPY MCP_GATEWAY.codex.toml /etc/codex/mcp/MCP_GATEWAY.toml
# The scripts of the harness layers before this one write their list again.
RUN set -e; for s in /usr/local/lib/oshbx/mcp-list-*; do [ -f "$s" ] || continue; sh "$s"; done
USER 1000
```

`MCP_GATEWAY.opencode.json`:

```json
{
  "type": "remote",
  "url": "http://host.openshell.internal:8811/mcp",
  "headers": { "Authorization": "Bearer {env:MCP_GATEWAY_AUTH_TOKEN}" },
  "oauth": false
}
```

`MCP_GATEWAY.claude.json`:

```json
{
  "type": "http",
  "url": "http://host.openshell.internal:8811/mcp",
  "headers": { "Authorization": "Bearer ${MCP_GATEWAY_AUTH_TOKEN}" }
}
```

`MCP_GATEWAY.codex.toml`:

```toml
url = "http://host.openshell.internal:8811/mcp"
bearer_token_env_var = "MCP_GATEWAY_AUTH_TOKEN"
```

- **Each script runs once more after the last fragment of its harness arrives.**
  An MCP plugin that builds before a harness plugin leaves its fragments for the script of that layer,
  and an MCP plugin that builds after it runs every script it finds.
  With `docker-mcp` on and nothing else, the layer of `claude` writes an empty list,
  the layer of `docker-mcp` adds its server to it,
  and the layer of `opencode` finds the fragment of `docker-mcp` and writes its own list.
- **The list is always there.**
  The layer of the harness runs its script, with no fragment or with many.
  The agent of a sandbox without an MCP plugin can't add a server either.
  The cost is in proposal.md, as two breaking changes.
- **The plugin of the harness holds the script:** it's the one that knows the format of its harness,
  and its layer is the last that is sure to run.
- **Why not a core `oshbx_mcp` declaration:** the plugin API has no hook for a build,
  and a script in the base would tie oshbx to the format of each harness.
- **A fragment for each harness:** the formats differ.
  OpenCode takes `type: remote` and `{env:NAME}`, and Claude Code takes `type: http` and `${NAME}`.
  A translation in `sh` is a parser of JSON, and the base has none.
- **The fragment of Codex is TOML by choice.**
  The list has to be TOML, since Codex reads its configuration from three TOML files.
  The fragment is what a plugin would paste into `managed_config.toml`,
  which keeps every key that Codex knows for a server, such as `startup_timeout_sec` or `enabled_tools`.
  That choice also spares the image a parser of JSON, which is a reason of tooling and the second one.
- **A fragment of JSON for Codex, translated by the script,** was the other option.
  It needs `jq` in the layer of Codex and a translation for each key,
  and the keys of Codex alone have no place in a file of JSON.
  The plugin mechanism of Codex brings a server in a `.mcp.json`, but its plugins are stored under `CODEX_HOME`,
  the directory of the agent.
  `requirements.toml` would still need its script.
- **Why two files for Codex:** Codex takes the definition of a server from its configuration,
  and allows it by name and by URL or command in `requirements.toml`, which a user can't override.
  `managed_config.toml` stands above the layers of a project and of a user.
- **The script of Codex drops its part first.**
  The `RUN` of `docker-mcp` runs the script again, and a second run must not double a table.
  It drops every table of `mcp_servers` and its marker, then writes its part at the end of each file,
  where a table may come.
- **`[mcp_servers]` alone** is the list of Codex with no server.
  From the docs of Codex, an empty table disables every server.
- **The build of Codex checks the definition:** the `RUN` that reads the configuration back comes after the script,
  and fails on a key that Codex doesn't know.
  `requirements.toml` is read without that check, and the image test covers its part with `codex mcp list`.
- **One file for the deny and the allows:** the order between the two files of `/etc/opencode` isn't documented.
  Within one file the order is the order of the array: `deny` on `*`, then `allow` on each name,
  as in the docs of OpenCode and in the local setup that worked.
  `opencode.jsonc` remains free of `policies`.
- **Why `opencode.json` and not a third file:** OpenCode reads two files in a directory,
  `opencode.json` and `opencode.jsonc`.
  `opencode.jsonc` is the bundled configuration, with comments, and a layer replaces it as a whole.
  The list takes `opencode.json`, and that file stops being the place for other settings.
- **Why `sh "$s"` behind `[ -f "$s" ]`:** an MCP plugin that sorts before every harness plugin doesn't find a script.
  In `sh` the pattern stays as it is when nothing matches, and the build goes on.
- **The check of a fragment** reads its first and its last character.
  The base has no parser of JSON, and the image test reads each list back through its harness.
- **A plugin of the user adds a server** with the `COPY` and `RUN` lines above and a fragment of its own.
  A plugin that sorts later replaces a server of the same file name.
- **Claude Code with an empty list** reads `{"mcpServers": {}}` and doesn't load a server.
  That is from its documentation alone, until the image test runs.
- **Codex with an empty list, and its `identity` entries,** are from its documentation alone too,
  until CI runs the image test.

### 2. No instruction line in the image

The instruction files belong to the harness layers.
The opencode layer writes `/etc/opencode/sandbox.AGENTS.md` after `docker-mcp` builds.
An append from this plugin would be overwritten, and each harness has a file of its own.
The mount stays.
The README gives the line for the instruction file that each harness plugin copies in.

### 3. The profile allows every tool and every revision

```yaml
id: mcp-gateway
display_name: 'Docker MCP Gateway'
description: 'Tools of a Docker MCP Gateway on the host'
category: other
credentials:
  - name: token
    description: 'Token for a gateway that runs with auth'
    env_vars: [MCP_GATEWAY_AUTH_TOKEN]
    required: false
    auth_style: bearer
    header_name: authorization
    stable_placeholder: true
endpoints:
  - host: host.openshell.internal
    port: 8811
    path: /mcp
    protocol: mcp
    enforcement: enforce
    allowed_ips: [172.17.0.1/32]
    mcp:
      allow_all_known_mcp_methods: true
      # Every revision OpenShell knows. A request in another one gets 403 until it is listed.
      versions: ['2025-03-26', '2025-06-18', '2025-11-25', '2026-07-28']
binaries: [/usr/local/bin/claude, /usr/local/bin/codex, /usr/local/bin/opencode]
```

- **`allow_all_known_mcp_methods: true`** instead of 400 lines of rules: `tools/call` passes for any name of tool,
  under the validation of tool names.
- **`versions`** lists the four revisions OpenShell knows, the widest setting there is.
  Without the key, OpenShell accepts `2025-11-25` alone, and a harness that speaks another revision gets 403.
  A request without an `MCP-Protocol-Version` header counts as `2025-03-26`, which gets 403 too.
  Wildcards don't exist.
- **`strict_tool_names`** stays at its default, `true`, which the wildcard matchers of a user need.
- **`allowed_ips`** is the value of the working profile: the bridge of Docker,
  where the sandbox reaches `host.openshell.internal`.
- **`binaries` lists the wrapper of Codex too.**
  Its fragment reads the same variable through `bearer_token_env_var`.
  A path that isn't in an image is harmless.
- **No rule for `server/discover`.**
  It's a core method of `2026-07-28`, which the option allows there.
  Under the 2025 revisions it would be denied, and no bundled harness is known to call it there.

A user who wants an allowlist copies `plugins/docker-mcp` into the plugins folder of the oshbx config
and adds to the endpoint:

```yaml
      rules:
        - allow: {tool: {any: [web_search_exa, web_fetch_exa]}}
```

With tool-specific allow rules, OpenShell limits `tools/call` to those names.
A user who wants the old behaviour copies the old endpoint block as it is.
The endpoint with every tool allowed and the endpoint with an allowlist each passed `openshell policy lint` offline,
as policy endpoints.
The profile itself lints only on a machine with a gateway.

### 4. The token comes from the credential store, and the plugin has no credential hook

A `docker_mcp_credential` function would make the plugin a credential plugin.
As the default, it would be asked for every variable of every profile.
The token is an entry of the store instead, like `GH_TOKEN`: `openshell/MCP_GATEWAY_AUTH_TOKEN` for `pass`.

What goes from the local plugin: `docker_mcp_token`, `docker_mcp_secret`, the hooks `setup_pre`,
`session_pre` and `setup_post`, the stamp and the restart of the gateway service.
The token of the gateway and its rotation stay with the user; after a change, `oshbx setup` passes the new value.

### 5. `required: false`, honoured by `oshbx setup` with a value in its place

```bash
# Whether the credential of $2 in the profile $1 is `required: false`.
profile_optional() { awk -v v="$2" '…' "$1"; }
```

The awk reads `env_vars` as `profile_vars` does, inline and block, and follows `required:` within the same credential.

```bash
    for var in "${vars[@]}"; do
      PROFILE_ID=$id
      if ! val="$(credential "$var")"; then
        # The definition in the image reads the variable, so the provider gets a value in its place.
        profile_optional "$profile" "$var" || exit 1
        val=oshbx-none
        log "no ${var} for profile ${id}: the credential is optional"
      fi
```

- **Each fragment reads the variable,** whatever the mode of the gateway.
  With a value, there's one path.
  An unauthenticated gateway ignores the header, because its auth middleware isn't installed.
- **The stand-in** is the fixed word `oshbx-none`, which no gateway takes for a token.
- **Why whatever made the hook stop:** `pass` returns 2 for a missing entry,
  `keychain-macos` returns 1 without its tool and 2 otherwise.
  The status of the hook doesn't say whether the entry is missing or the store failed.
  The stand-in is harmless either way, and every credential that isn't optional stops the setup as before.
- **The message of the hook still prints.** With `pass` and no entry:
  `ERROR: missing pass entry openshell/MCP_GATEWAY_AUTH_TOKEN (profile mcp-gateway); add it with: …`, then
  `==> no MCP_GATEWAY_AUTH_TOKEN for profile mcp-gateway: the credential is optional`.
  Capturing the error output of the hook would keep the first line from printing, for a few lines of code more.
  The line helps whoever runs the gateway with auth.
- **Why not a dummy value in the store, with `required: true`:** the setup would stop and ask for a token,
  a remedy for a problem that a gateway without auth doesn't have.
  That isn't optional.
- **Why not omit `--credential`:** what each harness makes of an absent variable isn't known.
- **The delta modifies `The credential hook`:** `oshbx-plugin-groups` is archived,
  so the requirement is in the main spec.
  The exception is part of the one requirement that says the setup stops, with two scenarios of its own.

### 6. One diagnose check

```bash
docker_mcp_diagnose() {
  if curl -fsS -m 2 http://127.0.0.1:8811/health >/dev/null 2>&1; then
    echo "ok    Docker MCP gateway"
  else
    echo "FAIL  Docker MCP gateway: nothing answers on port 8811 of the host; run the gateway as the README says"
    DIAG_FAILED=1
  fi
}
```

- **`/health`:** the gateway answers it with or without auth, so one check covers both.
- **Its own lines:** `link` is a helper of the core that the plugin API doesn't promise.
- **Why not the token and socket checks of the local plugin:** they knew one user's systemd units.
  `curl` joins the needs of the host in the README.

### 7. The limits of each harness

The list stops the agent from adding a server.
It doesn't make a harness read-only, and the audit found what the agent can still change.

- **Claude Code.**
  An entry in `deniedMcpServers` of the settings of the agent switches a server of the list off.
  The agent can't add one that way.
  The gateway uses `${MCP_GATEWAY_AUTH_TOKEN}` outside `env`,
  and such a server needs an entry in `allowedMcpServers` only where an allowlist is deployed.
  A layer that deploys one lists `http://host.openshell.internal:8811/*`.
- **OpenCode.**
  The root definition alone pins the URL of an allowed server, and a plugin that loads could rewrite it.
  That is an inference and hasn't been run.
  Today `plugin.use` denies nothing: a plugin dropped in `~/.config/opencode/plugins/` loaded in a run.
- **Codex.**
  From its docs, `-c`, the project layer and the user layer can change the headers of an allowed server
  or switch it off.
  A plugin of Codex can bring a server in its `.mcp.json`, and its plugins are stored under `CODEX_HOME`.
  From its docs, such a server loads unless `requirements.toml` has `plugins.<plugin>.mcp_servers`,
  and `features.plugins = false` closes it.
  That hasn't run.

Beyond MCP, for another change:

- **OpenCode:** `-*` in the list of plugins is not a control, and `plugin.use`,
  `skill.use` and `provider.use` with `deny` on `*` are the fix.
  Agents and commands have no action of a policy at all.
  The `AGENTS.md` and `CLAUDE.md` of a project load additively.
  `OPENCODE_DISABLE_AUTOUPDATE=0 opencode` bypasses the variable that `profile.sh` declares `readonly`,
  and `"update": "disable"` in `/etc/opencode/opencode.jsonc` is the fix.
- **Claude Code:** `DISABLE_AUTOUPDATER` doesn't block `claude update`, and `DISABLE_UPDATES` does.
  The bundled configuration doesn't pin the plugins, the marketplaces, the sideload flags, the hooks,
  the models or `apiKeyHelper`, and `--bare`, `--agent` and `--add-dir` are still available to the agent.
- **Codex:** `managed_config.toml` holds defaults that a user can change during a run,
  and enforcement belongs in `requirements.toml`.
  `in_app_updates = false` covers the desktop app alone.
  `/etc/codex/rules/` and `/etc/codex/hooks.json`, which the README of the plugin names, are unverified.

Each README of a harness should list what its harness still lets the agent change,
as it lists the questions its harness still asks.

### 8. One parity test over the harnesses

`tests/image.sh` finds each harness with `plugin_group`, under `plugins/`, and has a row for each:

- the file of its list, and how to tell that the list is empty;
- the command that lists its servers;
- the command that plants a server where its harness reads the configuration of a user;
- the form of a fragment.

A harness without a row fails the test, and a row without a harness fails it too.
A new harness can't land without its lock.

The row of Codex: `/etc/codex/requirements.toml` is its file, and its list is empty without a table of a server.
`codex mcp list` lists, a server in the `config.toml` of `CODEX_HOME` is the planted one, and a fragment is `*.toml`.
A line of `codex mcp list` that says `disabled` doesn't count as listed.
Codex prints that word for `enabled = false`.

The test builds three chains on the base:

1. the bundled plugins: each list has `MCP_GATEWAY`;
2. the harness plugins alone: each list is empty;
3. the bundled plugins and a second plugin for MCP, which the test writes from the lines the README gives:
   each list has `MCP_GATEWAY` and the server of that plugin.
   For Codex that server is one of stdio, with a `command` and no URL, so that the `identity` by command runs in CI.

In each final image, and for each row, the test checks that:

- the file of the list is there, belongs to root and isn't writable by the user of the image;
- a server planted as that user isn't in the output of the list command, with no network;
- each server the chain should list is in that output.

**The output of `opencode mcp list` counts only when it shows a server the test expects.**
Until then the test calls it again, after a pause.
For the empty list the test reads the file, since an empty output says nothing about the policy.

**Why three chains:** the first proves the list of the bundled plugins, the second the lock without any,
and the third the composition.
The layers of the harnesses are the same in the three, and the cache of Docker builds them once.

**CI runs the test**, in the job Test (sandbox images), on each pull request.
A checkout without Docker lints the test and can't run it.
The signal to fix the test or a script is a red job in CI.

### 9. The changes it builds on

`oshbx-plugin-groups` and `oshbx-harness-freedom` are archived.
The change modifies four requirements in the main specs: `The credential hook` of `setup`,
and `A layer extends or overrides the bundled configuration`,
`Freedom inside the sandbox` and `The settings oshbx may set` of `bundled-harnesses`.
The tests of the last two read the files of the repository, and the list isn't among them: they pass as they are.
By hand, the Purpose of `bundled-plugins` gets the plugin,
since a delta ignores the Purpose of a capability that exists.

`oshbx-codex-plugin` is archived too, and `plugins/codex` is in the tree.
This change gives Codex its script, its row and its fragment: the parity test finds every harness in the tree,
and a commit with Codex and without its script would fail it.
Its README says that the fixed list writes into `managed_config.toml` and `requirements.toml` of its layer,
and that a layer which replaces one of them runs the script after that.

## Risks / Trade-offs

- **The lock is a change for everyone.**
  The MCP servers of the host configuration,
  of a project and of the user scope of Claude Code stop loading. → A plugin brings each one, with a `COPY` line,
  a `RUN` line and a fragment, and each README of a harness shows them.
- **`opencode.json` belongs to the list.**
  A layer that put other settings there loses them to the script. → It replaces `opencode.jsonc` as a whole,
  and the README of OpenCode says so.
- **A fragment that passes the check and is still invalid** makes the file of its list unreadable,
  and OpenCode may skip the file and the deny with it. → The parity test reads each list back through its harness,
  and a fragment that isn't an object ends the build.
- **`opencode mcp list` can print an empty list** in a location it hasn't seen
  (issue #54192). → The test repeats the call until a server it expects shows, and reads the file for the empty list.
- **Claude Code with an empty list** is verified by its documentation alone. → The parity test runs `claude mcp list` on
  the second chain.
- **A harness without a row fails the parity test.** → A change that adds a harness brings its script and its row.
- **The list of Codex is from its documentation.**
  `[mcp_servers]` alone and the `identity` entries haven't run anywhere. → The image test in CI is the first run.
- **`tests/image.sh` doesn't run in a checkout without Docker.** → CI runs it on each pull request,
  and a red job there is the signal.
- **The default lets any tool through.**
  The deny list of the local profile is gone: the management tools of the gateway
  (`mcp-add`, `mcp-exec`, …)
  and the tools that write pass too. → A copy of the plugin with `rules` or `deny_rules` restores what a user wants.
- **The agent can take a server away.**
  In Claude Code, `deniedMcpServers` of the agent switches a listed server off. → That reduces what the agent has,
  and nothing in the documentation of Claude Code blocks it.
- **`allowed_ips` pins the bridge of Docker.**
  A gateway behind another driver needs another value. → Untested.
  The fix is a copy of the plugin with the other value.
- **A new MCP revision gets 403** until the profile lists it. → The comment in the profile says so.
- **`required: false` and the stand-in are unverified on a gateway.** → The first check on the host is `oshbx setup`
  with the plugin on, with a token in the store and without one.
- **A wrong token gets 401.**
  A harness may then look for OAuth and report the server as unavailable. → That's the signal.
  The README says so.

## Migration Plan

For everyone who had MCP servers in the configuration of the host or of a project:

1. Write a plugin with the `COPY` and `RUN` lines of design 1 and a fragment for each harness.
2. Build the chain again.

For the machine that runs the local plugin today:

1. If the gateway runs with auth, put its token in the store: `pass insert openshell/MCP_GATEWAY_AUTH_TOKEN`,
   or the form of the keychain or Secret Service plugin.
2. Drop the link of `mcp-gateway.yaml` from the stow setup.
   To keep the old policy, copy the old endpoint block into a copy of `plugins/docker-mcp`.
3. Run `oshbx setup`.

Rollback of the gateway: `oshbx plugins disable docker-mcp`, then `oshbx setup`.
The list stays, empty.
The list itself goes with the layers of `plugins/opencode`,
`plugins/claude` and `plugins/codex` of the commit before this change.
The optional credential in `setup.sh` does nothing for a profile with `required: true`.
