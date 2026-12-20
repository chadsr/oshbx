# Proposal

## Why

With the `github` plugin on, an agent acts on GitHub as the user: it pushes, and it changes pull requests and issues.
Inside the sandbox each bundled harness acts without asking.
A push or a pull request is then done before the user reads the diff that the pull brings back.
The merge is where the user reviews the work of the agent,
and a write on GitHub is the one thing the agent does that never passes through it.

## What Changes

- **The github plugin asks before a write on GitHub.**
  With the plugin on, each bundled harness asks the user before the agent runs `git push`
  or one of the 30 commands of `gh` that write on GitHub, as `gh pr create` and `gh repo fork`.
  The list is the same in each harness, and a read of `gh` never asks.
- **The rules live in the plugin alone.**
  The plugin has one file for each harness under `image/`,
  and its layer copies each where its harness reads it. oshbx puts none of these rules in the configuration of a
  harness, and with the plugin off no harness has them.
- **A place where a plugin adds a rule that asks.**
  Each bundled harness has a directory of its own where a plugin adds such a rule, one file for each plugin.
  Claude Code reads the directory itself.
  Codex and OpenCode keep the rule in a file of oshbx that a plugin can't write, and the script of each writes it there:
  `requirements.toml` for Codex and `opencode.json` for OpenCode.
  In every harness the rule asks, and the configuration of the host or of a project can't lift it.
- **The scripts that exist take the rules.**
  The script of Codex and the script of OpenCode append the rules of plugins to the file each writes already,
  and the fixed list of MCP servers stays as it is.
- **The pins move to the latest release.**
  OpenCode goes from 2.5.1 to 2.6.4 and Claude Code from 2.1.347 to 2.1.353,
  so that the rules run on the builds they were read in.
  Codex is at its latest, 0.179.0.
- **BREAKING:** with the `github` plugin on,
  a session stops on `git push` and on a command of the list until the user answers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-harnesses`: gains `The ask rules a plugin adds`,
  which gives each harness the directory a plugin adds a rule to,
  one requirement per harness on the form of the rule there,
  `The ask rules in Codex` and `The ask rules in OpenCode` on how their scripts apply them,
  and `The README of a harness says how a plugin adds an ask rule`.
- `bundled-plugins`: gains `The github plugin asks before a write on GitHub`,
  `The github plugin holds its ask rules alone` and `The layer of the github plugin copies its ask rules`.
  `The profile of GitHub comes with the plugin` lists the files of the rules.

## Impact

- **Code:** `plugins/github/image/` (three files and its `Dockerfile`),
  `plugins/codex/image/mcp-list` and `plugins/opencode/image/mcp-list`,
  and a comment in `plugins/codex/image/Dockerfile`.
  For the pins, the `Dockerfile` of OpenCode and the package files of Claude Code.
  Nothing in `lib/`.
- **Tests:** `tests/bundled-harnesses.bats`, `tests/bundled-plugins.bats` and `tests/image.sh`.
- **Documentation:** the README of `github` and of each harness, the page of each in the docs,
  `docs/src/plugins.md` and `docs/src/writing-a-plugin.md`.
