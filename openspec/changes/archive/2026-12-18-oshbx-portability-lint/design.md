# Design

## Context

The lint of the repository, `hk check --all`,
runs arbitre on the workflow through its `arbitre` step. arbitre has the `macos-gnu-flags` rule,
in its `pedantic` profile.
It reports the options of seven commands that the sources of Apple show macOS refuses.
It also finds the command behind `sudo`, `env`, `timeout` and `xargs`.
The linter lets that pass when the script handles the failure or calls the form of macOS as well.
It reads the `run:` scripts of the jobs of a workflow alone.

## Goals / Non-Goals

**Goals:**

- No list in `hk.pkl`: the options come from arbitre, with the rest of the rule.
- A pull request that adds such an option fails the lint.

**Non-Goals:**

- The commands that macOS lacks, as `nproc` and `timeout`: the rule reads options alone.
- The files under `tests/`, which the job on macOS runs.

## Decisions

- **The step reads each file of the host side as a `run:` script.**
  `arbitre -` reads a workflow from stdin.
  The step prints the six lines of a workflow around the file and pipes them.
  A list of patterns in `hk.pkl` is the alternative, and the one this change exists to avoid.
- **The step selects the rule by name, with `--strict-exit`.**
  The `pedantic` profile would turn its other rules on as well.
- **The workflow turns the rule on by its level alone.**
  `rules: macos-gnu-flags: error` enables the rule under the `default` profile and makes a finding fail the lint.
- **The step parses the POSIX side with the `sh` of the machine.**
  The spec requires `sh -n` where `/bin/sh` runs dash, and the runner of CI has that `sh`.
  `dash` by name would need a package that a Mac and Alpine don't have.

## Risks / Trade-offs

- [The rule skips a script that looks written for more than one system.
  One that calls `uname` or uses `gsed` is such a script] → Each file of the host side is for one system.
  The tests on macOS still run.
- [The line of a finding counts the six lines of the workflow around the file] → The finding prints the line itself.
- [The parse runs with dash alone on a host whose `/bin/sh` runs dash] → The lint job of CI runs on Ubuntu.
- [arbitre takes a new name in its version 3. hk has no step for it yet] → The change is kept on arbitre 2.7.2.
  The rule, its ID and the options of the command line are the same under the new name.
