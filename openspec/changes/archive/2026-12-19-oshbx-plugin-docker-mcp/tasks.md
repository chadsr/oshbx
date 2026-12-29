# Tasks

`oshbx-plugin-groups` and `oshbx-harness-freedom` are archived, and this change builds on both.
Each scenario of a delta gets a test named after it:

- `tests/setup.bats`: the two scenarios the delta adds to `The credential hook`
- `tests/bundled-harnesses.bats`: the three scenarios of `The fixed list of MCP servers`
  and the five of `The fixed list of MCP servers in Codex`, on copies of the scripts in temp dirs,
  and `The README gives both`
- `tests/image.sh`: `The list is empty` and `The agent can't add a server` in the image, over every harness
- `tests/bundled-plugins.bats`: the scenarios of `bundled-plugins` that read a file, and the three on the provider
- `tests/diagnose.bats`: the two of the gateway check

Each task ends with a command that runs in a checkout without Docker and without a gateway.
`tests/image.sh` is written and linted there, and CI runs it in Test (sandbox images) on each pull request.
The run on a machine with a gateway is the check of the maintainer after the merge.

`docker-mcp` isn't in `PROVIDER_PLUGINS` of `tests/test_helper.bash`: it has a layer, and its tests are its own,
next to those of `github`.

## 1. An optional credential

- [x] 1.1 In `tests/setup.bats`, add the tests of the two scenarios the delta adds to `The credential hook`.
      For `An optional credential without a value`,
      use a profile whose credential is `required: false` and a default credential plugin whose hook exits with 2.
      The setup goes on.
      The provider then gets the variable with a value that isn't empty,
      and the output says that the credential is optional.
      For `An optional credential with a value`, the hook gives the value and the provider gets it.
      Verify that `bats --print-output-on-failure tests/setup.bats` fails on the first and passes on the second.
- [x] 1.2 In `lib/oshbx/setup.sh`, add `profile_optional FILE VAR`,
      with the awk of `profile_vars` that follows `required:` within the credential.
      Make the loop over the profile variables go on with `oshbx-none` and a line of `log`
      when `credential` fails on an optional credential, by design 5.
      Every other credential still stops the setup as before.
      Verify that the tests of 1.1 pass and that `hk check lib/oshbx/setup.sh` passes.
- [x] 1.3 In `docs/src/commands.md`, where `oshbx setup` reads `env_vars`,
      say that a credential with `required: false` is optional.
      The setup goes on without a value, and the provider gets a value in its place.
      Verify that `vale docs/src/commands.md` passes and that `mdbook build docs` passes.

## 2. The fixed list of MCP servers

- [x] 2.1 In `plugins/opencode/image` and `plugins/claude/image`, add the script `mcp-list` of design 1.
      In the `Dockerfile` of each, copy the script to `/usr/local/lib/oshbx/mcp-list-opencode`
      and `/usr/local/lib/oshbx/mcp-list-claude`, and run it with `sh`.
      The layer of a harness writes its list with no fragment, and the build ends when a fragment isn't a JSON object.
      Verify that `hk check plugins/opencode/image plugins/claude/image` passes.
- [x] 2.2 In `plugins/codex/image`, add the script `mcp-list` of design 1.
      It reads the `*.toml` files of `/etc/codex/mcp`.
      It adds the table of each server to `/etc/codex/managed_config.toml`
      and its `identity` to `/etc/codex/requirements.toml`.
      The entry has the URL of the server or its command.
      It comes after what the layer wrote, and in the place of what an earlier run wrote.
      The build ends when a fragment has neither.
      The name of the server is a quoted key in both files.
      With no server, `requirements.toml` gets `[mcp_servers]` alone.
      In the `Dockerfile`, copy the script to `/usr/local/lib/oshbx/mcp-list-codex` and run it with `sh` after the `RUN`
      that writes `requirements.toml`.
      That is before the `RUN` that reads the configuration back.
      Verify that `hk check plugins/codex/image` passes.
- [x] 2.3 Add tests to `tests/bundled-harnesses.bats` for `The list is empty` and `Two plugins compose the list`.
      A test for `A later plugin replaces a server` goes in as well.
      Each one finds the harnesses with `plugin_group` under `plugins/`.
      For each harness it copies the script with its paths replaced.
      Then it runs the copy in a temp dir and reads the file it writes.
      A harness without a script fails the test.
      Add the scenarios of `The fixed list of MCP servers in Codex` on the script of Codex.
      Put both files of its layer in the temp dir too.
      Add that the `Dockerfile` of each harness copies its script and runs it.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` passes.
- [x] 2.4 In `plugins/opencode/README.md` and `plugins/claude/README.md`,
      rewrite the section `Extending and overriding` by design 1.
      `/etc/opencode/opencode.json` and `/etc/claude-code/managed-mcp.json` leave the places a layer extends with.
      A paragraph says how a plugin adds an MCP server: a file in the directory of the list and the `RUN` line.
      It also says that the list is always there.
      A server of the host or of a project stops loading.
      A plugin that sorts later replaces a server of the same name.
      The README of Claude Code says that Claude Code then takes its servers from that file alone.
      Make `docs/src/plugins/opencode.md` and `docs/src/plugins/claude.md` say the same.
      Update the test of `The README gives both` to read the new paragraph in each harness.
      Verify that `vale plugins/opencode plugins/claude docs/src/plugins/opencode.md docs/src/plugins/claude.md` passes,
      that `mdbook build docs` passes and that the test passes.
- [x] 2.5 In `plugins/codex/README.md`, say in `Extending and overriding` how a plugin adds an MCP server,
      as the README of OpenCode does.
      A plugin adds a file in `/etc/codex/mcp/` named after the server, in TOML.
      The file has the keys of the table of that server: a `url`, or a `command` for a server of stdio.
      Then comes the `RUN` line that runs each script of the fixed list.
      Say that a layer which replaces `managed_config.toml` or `requirements.toml` runs the script of Codex after that,
      or the list is lost.
      Make `docs/src/plugins/codex.md` say the same.
      The test `The README gives both` reads the README of Codex too.
      Verify that `vale plugins/codex/README.md docs/src/plugins/codex.md` passes,
      that `mdbook build docs` passes and that the test passes.
- [x] 2.6 In `tests/image.sh`, add the parity test of design 8.
      It finds each harness with `plugin_group` under `plugins/` and fails when a harness has no row
      or a row has no harness.
      A row gives the file of the list, how to tell that the list is empty, and the command that lists the servers.
      It also gives the command that plants a server where the harness reads the configuration of a user,
      and the form of a fragment.
      The row of Codex has `/etc/codex/requirements.toml`, `codex mcp list`,
      the `config.toml` of `CODEX_HOME` and `*.toml`.
      Build the three chains.
      For each row of each final image, check that the file belongs to root and isn't writable by the user of the image.
      Check that a planted server isn't in the output of the list command, with no network.
      The check also covers that each server the chain should list is.
      Call `opencode mcp list` again until a server it expects shows.
      The second plugin brings a server of stdio to Codex.
      Verify that `hk check tests/image.sh` passes.
      CI runs the test in Test (sandbox images).

## 3. The plugin

- [x] 3.1 Rename `plugins/docker-mcp/mcp-gateway.yaml` to `profile.yaml` and cut it down to the profile of design 3.
      That profile has the credential `required: false`,
      and one endpoint with `allow_all_known_mcp_methods: true` and the four revisions.
      It also has `path: /mcp` and `allowed_ips`, but neither `rules` nor `deny_rules`.
      Verify that `openshell policy lint` passes on a policy file with the endpoint in it.
- [x] 3.2 Cut `plugins/docker-mcp/plugin.sh` to the mount and `docker_mcp_diagnose` of design 6: no credential function,
      no token file, no hook `setup_pre`, `session_pre` or `setup_post`.
      Verify that `hk check plugins/docker-mcp/plugin.sh` passes.
- [x] 3.3 Replace `plugins/docker-mcp/image/` with the `Dockerfile` of design 1 and two fragments of the server,
      `MCP_GATEWAY.opencode.json` and `MCP_GATEWAY.claude.json`.
      The `Dockerfile` copies them into `/etc/opencode/mcp/` and `/etc/claude-code/mcp/` and runs the scripts it finds.
      It edits no file of the instructions.
      Verify that `hk check plugins/docker-mcp/image` passes.
- [x] 3.4 Give Codex its server in the plugin.
      `plugins/docker-mcp/image/MCP_GATEWAY.codex.toml` has the URL of the gateway and `bearer_token_env_var`,
      and the `Dockerfile` copies it to `/etc/codex/mcp/MCP_GATEWAY.toml`.
      It still has no other `COPY`, `ADD` or `RUN`.
      `binaries` of `profile.yaml` gains `/usr/local/bin/codex`.
      The README and `docs/src/plugins/docker-mcp.md` show the third file and its `COPY` line.
      Add the test of `The server in Codex` to `tests/bundled-plugins.bats`, and update `Nothing else`,
      `No other file changes`, `The profile matches the binaries` and `A server of their own`.
      Verify that `hk check plugins/docker-mcp` passes,
      that `bats --print-output-on-failure tests/bundled-plugins.bats` passes,
      that `vale plugins/docker-mcp docs/src/plugins/docker-mcp.md` passes and that `mdbook build docs` passes.
- [x] 3.5 In `tests/bundled-plugins.bats`, add tests for `The plugin is on`,
      `The plugin is off` and `The plugin turned off after a setup`.
      Also add tests for `The mount` (by its line of declaration in `plugin.sh`),
      `No other file changes` and `The profile matches the binaries`.
      Tests for `Nothing else` and `No rule` go in as well.
      The tests are on those of GitHub for the three on the provider.
      In `tests/diagnose.bats`, add `The gateway is down` and `The gateway is up`,
      with a `curl` on the PATH of the test.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats tests/diagnose.bats` passes.

## 4. The docs of the plugin

- [x] 4.1 Rewrite `plugins/docker-mcp/README.md` by `The README of a bundled plugin`.
      The README tells what the plugin needs on the host and in the sandbox, and what it declares.
      On the host the plugin needs the gateway on port 8811, with a token or with `--allow-unauthenticated`, and `curl`.
      The README also gives the line for the instruction file of a harness.
      For the token, it says where the credential plugins keep `MCP_GATEWAY_AUTH_TOKEN`.
      For an allowlist, it shows the copy of the plugin with a `rules` entry.
      It says that each harness loads its MCP servers from the fixed list alone.
      It also shows the lines a plugin of the user adds for a server of its own.
      It links to its page of the docs, as `plugins/github/README.md` does.
      Add tests of `The instruction line`, `With and without a token`,
      `An allowlist of their own` and `A server of their own` to `tests/bundled-plugins.bats`.
      Verify that `vale plugins/docker-mcp` passes and that the four tests pass.
- [x] 4.2 Add `docs/src/plugins/docker-mcp.md`,
      list it in `docs/src/SUMMARY.md` and in the table of `docs/src/plugins.md`.
      Verify that `vale docs/src/plugins/docker-mcp.md` passes and that `mdbook build docs` passes.
- [x] 4.3 In `openspec/specs/bundled-plugins/spec.md`, extend the Purpose by hand:
      `docker-mcp` brings the tools of a Docker MCP Gateway on the host through a provider profile.
      A delta ignores the Purpose of a capability that exists.
      Verify that `hk check openspec/specs/bundled-plugins/spec.md` passes.

## 5. The whole

- [x] 5.1 In `tests/image.sh`, add `/etc/opencode/opencode.json`, `/etc/opencode/mcp`,
      `/etc/claude-code/managed-mcp.json`, `/etc/claude-code/mcp` and `/etc/codex/mcp` to what must be there.
      Each of them must belong to root.
      Check that each fragment of the final image equals the file of its plugin, byte for byte.
      That covers the scenarios `The server in OpenCode`, `The server in Claude Code` and `The server in Codex`.
      Verify that `hk check tests/image.sh` passes.
      CI runs the test in Test (sandbox images).
- [x] 5.2 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-plugin-docker-mcp --strict`.
      Verify that each passes.

## Workflow follow-up

- `oshbx-codex-plugin` is archived, and the README of Codex says how its fixed list is written.
- The hardening of everything but MCP is another change, from decision 7 of the design.
