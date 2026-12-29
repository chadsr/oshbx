# Tasks

Each scenario of the delta of `bundled-harnesses` gets a test in `tests/bundled-harnesses.bats`,
named after its scenario, with a case for each bundled harness.
The suite is red from task 1.1 until 1.3 has run.
Each README lists the settings of its harness under the kinds of design 5, with what fails without each.
The docs pages of `docs/src/plugins/` say the same at length, and they change with the READMEs.

## 1. OpenCode

- [x] 1.1 In `tests/bundled-harnesses.bats`, add a case for OpenCode to each scenario of the requirements `Freedom
      inside the sandbox`, `Files a push sends in are readable`, `The bundled configuration stands over the
      configuration of the user`, `A layer extends or overrides the bundled configuration` and `The settings oshbx
      may set`.
      Make the test of the scenario `No update from inside` read `image/profile.sh`, and make the one of
      `No provider in the image` expect no `policies`.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` fails on each new case, apart from
      the ones on the layer as it is: `It belongs to root`, `The place a harness reads over the configuration of a
      user`, `The place is empty` and `The pair is everywhere`.
- [x] 1.2 In `plugins/opencode/image/opencode.jsonc`, drop `policies`, `update`,
      the `external_directory` permission and the example `policies` line of the MCP comment.
      Allow `read` on `*.env` and `*.env.*`.
      The layer of `docker-mcp` added an `mcp.use` allow to that `policies` block with `awk`,
      and its build failed when the block was missing.
      Drop the step, with the words of the README of `docker-mcp` that tell of it.
      Verify that the OpenCode cases pass and that `hk check plugins/opencode/image/opencode.jsonc` passes.
- [x] 1.3 In `plugins/opencode/README.md`, add three sections by design 5 and design 6.
      One tells what oshbx sets, with what fails without each setting.
      Another tells what OpenCode still asks
      (`question` and the first web search), and how a layer extends or overrides.
      Say that `docker-mcp` writes `/etc/opencode/opencode.json` when it's on.
      Make `The configuration of the sandbox` and `Customizing` of `docs/src/plugins/opencode.md` say the same.
      Verify that `vale plugins/opencode docs/src/plugins/opencode.md` passes, that `mdbook build docs` passes,
      and that the README cases of the suite pass.

## 2. Claude Code

- [x] 2.1 In `tests/bundled-harnesses.bats`,
      add a case for Claude Code to each scenario of the five requirements of 1.1 above.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats` fails on each new case.
      Leave out the ones on the layer as it is and `Each bundled rule allows`.
      The file of Claude Code has no rule.
- [x] 2.2 In `plugins/claude/image/managed-settings.json`, add `permissions.defaultMode`,
      `skipDangerousModePermissionPrompt` and `sandbox.enabled` by design 1.
      Verify that the Claude Code cases pass and that `hk check plugins/claude/image/managed-settings.json` passes.
- [x] 2.3 In `plugins/claude/README.md`, add the three sections of 1.3 by design 5 and design 6.
      List what fails without each setting, and the questions Claude Code still asks: the `rm` prompt,
      the dialog on trust, `AskUserQuestion` and the MCP tools marked `requiresUserInteraction`.
      Make `The configuration of the sandbox` of `docs/src/plugins/claude.md` say the same.
      Verify that `vale plugins/claude docs/src/plugins/claude.md` passes, that `mdbook build docs` passes,
      and that the README cases of the suite pass.

## 3. The whole

- [x] 3.1 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-harness-freedom --strict`.
      Verify that each passes.

## Workflow follow-up

- `oshbx-plugin-groups` is archived (2026-12-19), and its spec `bundled-harnesses` is there for this delta to modify.
  This change was planned before that, on the layout with `agents/`.
- `oshbx-codex-plugin` builds on this change: its rows join the tests written here.
  Before it's applied, its delta moves to `bundled-harnesses` and its paths to `plugins/`, as this one did.
