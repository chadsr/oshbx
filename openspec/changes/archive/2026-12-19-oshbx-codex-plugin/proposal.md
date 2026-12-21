# Proposal

## Why

oshbx bundles two harnesses, OpenCode and Claude Code.
Codex, the harness of OpenAI, is missing.
`oshbx-harness-freedom` sets the rule a new harness has to meet,
from the freedom of the agent to the few settings oshbx may set.
This change builds on it, and Codex is the first harness to meet the rule from the start.
The `openai` plugin already brings the profile of the OpenAI API, which Codex can share.

## What Changes

- **Codex as a bundled harness.**
  `plugins/codex` registers the command `codex`, which a session runs in the sandbox.
  It follows the layout of the two others: `plugin.sh`, `image/`, `network.yaml` and a `README.md`.
- **The layer installs the package of npm the way npm lays it out.**
  Codex 0.179.0 comes as a static binary for x86_64 and for aarch64, pinned by the integrity of npm.
- **Its state is in one volume.**
  `<sandbox>-codex` at `/sandbox/.local/share/codex`, with `CODEX_HOME` `readonly`.
- **The bundled configuration is of the three kinds and of nothing else.**
  `/etc/codex/managed_config.toml` turns the sandbox of Codex off and turns the update check,
  the analytics and the feedback off.
  `/etc/codex/requirements.toml` turns the updates from inside the app off.
  It also contains the instructions of oshbx.
  The daemon, the login method and the approvals stay as Codex has them.
- **The key.**
  A profile gives the key as `OPENAI_API_KEY`, and Codex reads `CODEX_API_KEY`.
  The command of the agent maps one to the other.
- **The `openai` plugin lists the Codex binary,** so Codex shares the profile of the OpenAI API.
- **The checkout is trusted.**
  A push writes the trust of the checkout into the `config.toml` of the sandbox.
  The copy replaces that file at each push, and Codex would otherwise ask about trust at each session.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-harnesses`: requirements for the Codex harness, for the documentation it follows and for its README.
  "Layout of a bundled harness" and "Both harnesses run on the base" cover three harnesses.
- `bundled-plugins`: the profile of the OpenAI API gives the `codex` binary its key too.

## Impact

- **Code:** `plugins/codex/` (new), `plugins/openai/profile.yaml`, `plugins/openai/README.md` and `renovate.jsonc`.
- **Documentation:** the page `docs/src/plugins/codex.md` and its line in `docs/src/SUMMARY.md`,
  the row of `docs/src/plugins.md`, and `docs/src/plugins/openai.md`.
- **Tests:** `tests/bundled-harnesses.bats`, `tests/bundled-plugins.bats` through `tests/test_helper.bash`,
  `tests/sandbox-image.bats` and `tests/image.sh`.
- **Dependencies:** `@openai/codex` 0.179.0 from npm, pinned by integrity in `plugins/codex/image/package-lock.json`.
- **Nothing is BREAKING.**
