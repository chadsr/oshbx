# Tasks

The harness conforms to the requirements that `oshbx-harness-freedom` adds to `bundled-harnesses`.
Its case joins the test of each of their scenarios.
Each scenario of the deltas gets a test in `tests/bundled-harnesses.bats` or in `tests/bundled-plugins.bats`,
named after it.
The suite is red from 1.1 until 3.2 has run.
`tests/image.sh` builds the harness from 2.3 on.

## 1. The tests

- [x] 1.1 In `tests/bundled-harnesses.bats`, add a test for each scenario of the requirements `The Codex harness`,
      `Codex follows its documentation`, `The README of the Codex harness gives its profile`,
      `Layout of a bundled harness` and `Both harnesses run on the base`.
      Add the case of Codex to the test of each scenario that `oshbx-harness-freedom` writes,
      and to each test that lists the harnesses by name.
      `bundled_config` reads JSON alone: the cases of Codex read its TOML another way.
      In `tests/bundled-plugins.bats`, cover both binaries of the `openai` row.
      Verify that `bats --print-output-on-failure tests/bundled-harnesses.bats tests/bundled-plugins.bats` fails on each
      new case.
- [x] 1.2 In `tests/test_helper.bash`, make the row of `openai` in `PROVIDER_PLUGINS` end in
      `/usr/local/bin/opencode, /usr/local/lib/codex/bin/codex`.
      In `tests/image.sh`, add `/etc/codex` to the directories that belong to root,
      `CODEX_HOME=/sandbox/.local/share/codex` to the pinned variables and `codex` to the commands that run.
      Verify that the provider cases of `tests/bundled-plugins.bats` fail.

## 2. The harness

- [x] 2.1 Create `plugins/codex/plugin.sh` by design 3 and design 6: `oshbx_harness codex`, the volume,
      `codex_push_clean`, `codex_push_post` with the copy and the trust, and `codex_image_built`.
      Verify that the plugin cases pass and that `hk check plugins/codex/plugin.sh` passes.
- [x] 2.2 Create `plugins/codex/image/`.
      Put in `package.json` and its lock file by design 2, and `managed_config.toml` by decision 4.
      `Dockerfile` and the wrapper `codex` follow design 1, decision 7 and decision 9.
      `profile.sh` goes in, and `sandbox.AGENTS.md` as a link to `../../../lib/oshbx/sandbox.AGENTS.md`.
      Verify that the layer cases pass and that `hk check plugins/codex/image` passes.
- [x] 2.3 Create `plugins/codex/network.yaml` by decision 8.
      Add `codex` to `.styles/config/vocabularies/oshbx/accept.txt` when `vale` flags it.
      Verify that the endpoints case passes and that `hk check plugins/codex/network.yaml` passes.

## 3. The profile and the documentation

- [x] 3.1 In `plugins/openai/profile.yaml`, add `/usr/local/lib/codex/bin/codex` to `binaries`.
      In `plugins/openai/README.md` and in `docs/src/plugins/openai.md`,
      say that the profile is for the `opencode` and `codex` harnesses, and give both binaries.
      Verify that the `openai` cases pass and that `vale plugins/openai docs/src/plugins/openai.md` passes.
- [x] 3.2 Write `plugins/codex/README.md` by design 4, decision 5 and decision 6 of this design,
      and by the requirement `A layer extends or overrides the bundled configuration` of `bundled-harnesses`.
      Say what the harness registers, persists, copies in and removes.
      Then the settings with their reasons and the questions Codex keeps.
      Last, the place a layer extends with
      (`/etc/codex/config.toml`, `rules/` and `hooks.json`)
      and the way a layer overrides (replacing `managed_config.toml` or `requirements.toml`).
      Say that a plugin which replaces one of the two files must sort after `codex` by name.
      Write `docs/src/plugins/codex.md` from it, as the page of `claude` stands for its README,
      and list it after `claude` in `docs/src/SUMMARY.md`.
      Verify that `vale plugins/codex docs/src/plugins/codex.md` passes, that `mdbook build docs` passes,
      and that the README cases pass.
- [x] 3.3 In `docs/src/plugins.md`, add the row of the codex harness to the table of the bundled plugins.
      In `renovate.jsonc`, group `@openai/codex-*` the way `@anthropic-ai/claude-code-*` is grouped.
      Verify that `vale docs/src/plugins.md` passes and that `hk check renovate.jsonc` passes.
- [x] 3.4 In the `## Purpose` of `openspec/specs/bundled-harnesses/spec.md`, say Codex with the two others.
      Verify that `openspec validate --specs --strict` passes.

## 4. Final checks

- [x] 4.1 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-codex-plugin --strict`.
      Verify that each passes.

## Workflow follow-up

- `oshbx-ci-image-matrix` builds the images on a runner of arm64 too,
  which makes the scenario `Alpine on aarch64` of `Both harnesses run on the base` real.
- `oshbx-plugin-groups` is archived (2026-12-19): `plugins/codex` calls `oshbx_harness codex`,
  and this delta modifies `bundled-harnesses`, which holds the requirements of `oshbx-harness-freedom`.
