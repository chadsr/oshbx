# Design

## Context

The lint of the repository, `hk check --all`,
runs jactionlint on the workflow through its `jactionlint` step. proposal.md gives the rest. jactionlint has the
`macos-gnu-flags` rule, in its `pedantic` profile.
It reports the options of seven commands that the sources of Apple show macOS refuses,
it finds the command behind `sudo`, `env`, `timeout` and `xargs`,
and it keeps quiet when the script handles the failure or calls the form of macOS as well.
It reads the `run:` scripts of the jobs of a workflow alone.

## Goals / Non-Goals

**Goals:**

- No list in `hk.pkl`: the options come from jactionlint, with the rest of the rule.
- A pull request that adds such an option fails the lint.

**Non-Goals:**

- The commands that macOS lacks, as `nproc` and `timeout`: the rule reads options alone.
- The files under `tests/`, which the job on macOS runs.

## Decisions

- **The step reads each file of the host side as a `run:` script.**
  `jactionlint -` reads a workflow from stdin.
  The step prints the six lines of a workflow around the file and pipes them.
  A list of patterns in `hk.pkl` gives the alternative, and the one this change exists to avoid.
- **The step selects the rule by name, with `--strict-exit`.**
  The `pedantic` profile would turn its other rules on as well.
- **The workflow turns the rule on by its level alone.**
  `rules: macos-gnu-flags: error` enables the rule under the `default` profile and makes a finding fail the lint.
- **The step parses the POSIX side with the `sh` of the machine.**
  The spec requires `sh -n` where `/bin/sh` runs dash, and the runner of CI has that `sh`.
  `dash` by name would need a package that a Mac and Alpine don't have.

## Risks / Trade-offs

- [The rule skips a script that looks written for more than one system,
  as one that calls `uname` or uses `gsed`] → No file of the host side does, and the tests on macOS still run.
- [The line of a finding counts the six lines of the workflow around the file] → The finding prints the line itself.
- [The parse runs with dash alone on a host whose `/bin/sh` runs dash] → The lint job of CI runs on Ubuntu.
- [jactionlint takes a new name in its version 3,
  and hk has no step for it yet] → The change stays on jactionlint 2.7.2.
  The rule, its ID and the options of the command line stay the same under the new name.
