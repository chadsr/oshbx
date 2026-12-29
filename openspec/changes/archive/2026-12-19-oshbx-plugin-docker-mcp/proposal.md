# Proposal

## Why

`plugins/docker-mcp` is a local plugin that works with OpenCode alone.
It edits `opencode.jsonc` and gives its credential to `/usr/local/bin/opencode` alone.
Its tool policy has 556 lines, the choice of one user.
The plugin should be bundled with oshbx and work with any harness.
Its profile should be the smallest that works.
A token is not a condition: not everyone runs the Docker MCP Gateway with auth.

The agent of a sandbox can add an MCP server for its next session.
The bundled configuration of OpenCode has no policy on MCP servers.
Claude Code takes its servers from any file of a user while `/etc/claude-code/managed-mcp.json` is absent.
A fixed list under `/etc`, composed at build time from what the plugins bring, closes that for every harness.

## What Changes

- A fixed list of MCP servers in each bundled harness.
  The plugin of each harness comes with a script.
  It writes the one file its harness takes MCP servers from, out of the files of a directory of its own under `/etc`.
  That file is JSON for OpenCode and Claude Code, and TOML for Codex.
  Its layer runs the script, and the list is there even when no plugin adds a server.
  For OpenCode the file has a policy that denies every MCP server but those in the list.
  For Codex the file is `/etc/codex/requirements.toml`, which allows each server by name,
  and by its URL or by its command.
- A bundled `docker-mcp` plugin: `profile.yaml`
  (renamed from `mcp-gateway.yaml`),
  `plugin.sh`, a README, and an `image/Dockerfile` with three fragments of the server `MCP_GATEWAY`,
  one for each harness.
  Any plugin adds an MCP server the same way, and a plugin that sorts later replaces a server of the same name.
- **BREAKING**: the MCP servers of the configuration of the host,
  of the `.mcp.json` of a project and of the user scope of Claude Code stop loading.
  A plugin brings each one from now on.
- **BREAKING**: `/etc/opencode/opencode.json` is the list of OpenCode.
  A layer that put other settings there replaces `/etc/opencode/opencode.jsonc` as a whole instead.
- A parity test in `tests/image.sh`.
  It finds each harness by its group and fails when one is missing from it.
  In three images it checks that a server the agent plants doesn't load and that each server of the list does.
  CI runs it in Test (sandbox images) on each pull request.
- The profile allows every tool: `allow_all_known_mcp_methods: true` over the four MCP revisions OpenShell knows,
  with no `rules` and no `deny_rules`.
  A user who wants an allowlist adds `rules` in a copy of the plugin directory.
- **BREAKING** for the local setup: the token comes from the credential store (`openshell/MCP_GATEWAY_AUTH_TOKEN`),
  as for every other profile.
  The token file, the `docker-mcp-token` call, the restart of the gateway service and the drift check go.
- The token is optional: the credential of the profile is `required: false`,
  and `The credential hook` of `setup` gets an exception for it.
- `oshbx diagnose` checks that the gateway answers on port 8811.
- A docs page for the plugin, and the Purpose of `bundled-plugins` names it.
- Not here:
  - `.mcp.json`: four harnesses read it and no standard backs it.
  - A core `oshbx_mcp` declaration.
    The plugin API has no hook for a build.
    A script in the base would tie oshbx to the format of each harness.
    The script belongs to the plugin of the harness, which knows that format.
  - A fragment of JSON for Codex, translated by the script.
    Codex reads its configuration as TOML, and the fragment is what a plugin would paste into that file.
    The translation would need a parser of JSON in the layer of Codex, for no gain.
  - More on the plugin of Codex: this change gives it its script, its row and its fragment alone.
  - The hardening of everything but MCP: plugins, skills, agents, instructions and updates are another change.
  - Running the gateway.
  - A test against a gateway that runs.
    The tests cover the setup without a token and the diagnose check with stubs.
    The run on the machine of the gateway is the check of the maintainer.
  - The `/mnt/mcp-downloads` instruction line: the README names it for the instruction file of the user.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-plugins`: adds the `docker-mcp` plugin and the profile of the gateway.
  The plugin brings a mount, a diagnose check and a layer of three fragments.
  The profile allows every tool, and the token is optional.
- `bundled-harnesses`: adds `The fixed list of MCP servers`,
  `The fixed list of MCP servers in Codex` and `MCP servers come from the list alone`.
  `Freedom inside the sandbox` and `The settings oshbx may set` get the list as their one exception.
  `A layer extends or overrides the bundled configuration` says how a plugin adds an MCP server.
- `setup`: `The credential hook` gets an exception for a credential with `required: false`.

## Impact

- Code: `plugins/docker-mcp/**` (new to git), the `image/` of `plugins/opencode`, `plugins/claude` and `plugins/codex`,
  the README of each harness plugin, `lib/oshbx/setup.sh`, `tests/setup.bats`, `tests/bundled-harnesses.bats`,
  `tests/bundled-plugins.bats` and `tests/image.sh`.
- Docs: `docs/src/plugins/docker-mcp.md`, `docs/src/plugins/opencode.md`, `docs/src/plugins/claude.md`,
  `docs/src/plugins/codex.md`, `docs/src/commands.md`, `docs/src/SUMMARY.md`, `docs/src/plugins.md`.
- Specs: deltas of `bundled-plugins`, `bundled-harnesses` and `setup`, and the Purpose of `bundled-plugins` by hand.
- Order: `oshbx-plugin-groups`, `oshbx-harness-freedom` and `oshbx-codex-plugin` are archived.
  `plugins/codex` is in the tree.
  This change gives Codex its script, its row and its fragment, so that the tests pass in a tree with it.
- CI: `tests/image.sh` runs in Test (sandbox images) on each pull request.
  A checkout without Docker lints it and can't run it.
- OpenShell: the profile lints and imports only on a machine with a gateway.
  The endpoint with every tool allowed and the endpoint with an allowlist each passed `openshell policy lint` offline.
