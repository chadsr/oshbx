# Proposal

## Why

Since `oshbx-macos`, an option that the tools of macOS lack meets the `test-macos` job alone.
It runs on `main` and by `workflow_dispatch` alone: a pull request that adds one turns `main` red.
The spec asks as well that the sandbox side parse under `sh -n` where `/bin/sh` runs dash, and nothing checks it.

## What Changes

- **The lint reports the options of GNU that macOS lacks in the host side**,
  with the `macos-gnu-flags` rule of arbitre. arbitre is the linter of the workflow, and the lint already runs it.
  It reads each file of the host side as the `run:` script of a job that runs on macOS.
- **The same rule reads the workflow**, at the level of an error.
- **The lint parses the sandbox side and the helper scripts of the layers with `sh -n`**,
  which runs dash on the runner of CI.

The commands remain unchanged.
The change has nothing **BREAKING**.

## Capabilities

### Modified Capabilities

- `portability`: the lint reports an option that macOS lacks in the host side and in the workflow,
  and parses the POSIX side with `sh -n`.
- `verification`: the lint covers both.

## Impact

Lint: `hk.pkl` gains a `macos-gnu-flags` step and an `sh-parse` step, plus the new file `.github/arbitre.yaml`.
Specs: `portability`, `verification`.
