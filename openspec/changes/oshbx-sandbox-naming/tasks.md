# Tasks

The name runs through `oshbx`, one library, one file of `integration/` and four files of the archive.
Each group brings its tests with its code.
A case is in the file of the capability it stands for, and it's named after the requirement and its scenario.
Apply the change after `oshbx-openshelld-ci` and `oshbx-local-state` are archived.
The first brings `integration/`.
After the second, oshbx doesn't make a volume of a sandbox.

## 1. The name

- [x] 1.1 In `tests/sandbox-lifecycle.bats`,
      make the case of `Name of a sandbox (A long directory name)` use the directory `a-very-longname` and count 19.
      Add five cases to it:

      - `(A short directory name)`: `App` gives a name that matches `^app-[0-9a-f]{6}$`.
      - `(A name with other characters)`: `My_Project (2)` gives `^my-project-2-[0-9a-f]{6}$`.
      - `(A dash next to other characters)`: `a-_b` gives `^a-b-[0-9a-f]{6}$`.
      - `(A cut at a dash)`: `abc-def-ghi-jkl` gives `^abc-def-ghi-[0-9a-f]{6}$`.
      - `(A name without a letter or a digit)`: `(_)` gives `^repo-[0-9a-f]{6}$`.

      In the same file, replace the glob on the state files with `*.env`.
      Verify that `bats --print-output-on-failure tests/sandbox-lifecycle.bats` fails on the six cases.

- [x] 1.2 In `oshbx`, cut `REPO_BASE` to 12 characters instead of 5.
      Drop the prefix from `SANDBOX_NAME` and take 6 hex digits of the hash.
      Replace the comment: 12 characters, a `-` and 6 hex digits are the 19 the gateway takes.
      In `tests/test_helper.bash`, add `sb_base DIR`, the name of the directory cleaned as `oshbx` cleans it
      (`repo` when nothing is left).
      Make `sb_name` print its first 12 characters without a `-` at the end, a `-`,
      and the first 6 hex digits of the hash of the path,
      and make `sb` and `made_sandbox` take the path of the checkout from it.
      Verify that the six cases pass with the rest of the suite (`make test`), and that `hk check oshbx lib` passes.

- [x] 1.3 In `tests/sandbox-lifecycle.bats`, add `Name of a sandbox (A name with other characters): push, a session,
      pull, an extra checkout, prune and discard go through with the name of 19 characters`.
      The repository is in `_My_Project Number (2)-x`. The harness persists a directory,
      as in the scenario `The sessions and the history` of `A persisted directory is saved on the machine`,
      and the plugin `p` declares an extra checkout,
      as in the scenario `A declared checkout is synced` of `Declaring an extra checkout`.
      Each command goes through with the name `my-project-n-<6 hex digits>`. Its sandbox, state files, ref
      and the directory of its saved state are found through it.
      Verify that the case passes. A failure that isn't about the name is a bug of quoting in a path with a blank:
      fix it here.

## 2. The stop

- [x] 2.1 In `tests/sandbox-lifecycle.bats`, add the cases of `A name two repositories share`.
      `(Another repository has the name)`: the state file of the name of a repository records another directory.
      `oshbx <dir> push` and `oshbx <dir> discard` stop.
      The message gives both directories, and the log of the mocks shows that oshbx didn't create, upload into,
      or delete a sandbox.
      `(The state file records this repository)`: the command goes on.
      Verify that `bats --print-output-on-failure tests/sandbox-lifecycle.bats` fails on the first case.
- [x] 2.2 In `oshbx`, after `STATE` is computed,
      stop with the two directories when the state file exists and its `dir=` isn't `$TOP`.
      Verify that both cases pass, and that `hk check oshbx lib` passes.

## 3. The files of the state home

- [x] 3.1 In `tests/sandbox-lifecycle.bats`,
      add `Prune forgets a sandbox that no longer exists (A file that isn't a sandbox's)`:
      the state home holds `notes.env`, `notes.sync.lock`, `app-123456.codex-x.env` and the directory `notes.state`.
      `oshbx prune --state` leaves the four and doesn't say it forgot anything.
      Verify that `bats --print-output-on-failure tests/sandbox-lifecycle.bats` fails on the cases of a sandbox that's
      gone and of a pull with an extra checkout, which the globs on the prefix no longer find.
- [x] 3.2 In `oshbx`, define `SANDBOX_NAME_PATTERN` next to the name: `[a-z0-9-]{1,12}-[0-9a-f]{6}`.
      In `lib/oshbx/sync.sh`, make `prune` and `checkout_holders` glob `*` instead of the prefix,
      and check each candidate against the pattern: the state files and the directories of the saved state in `prune`,
      and the state files of the extra checkouts in `checkout_holders`.
      Verify that
      `bats --print-output-on-failure tests/sandbox-lifecycle.bats tests/extra-checkouts.bats tests/pull.bats tests/pull-recovery.bats tests/pull-conflicts.bats`
      passes, and that `hk check oshbx lib` passes.

## 4. The integration tests

- [ ] 4.1 In `integration/gateway/sandbox-lifecycle.bats`,
      put the repository of the file in the directory `oshbx-_sandbox-lifecycle`, a dash next to an underscore:
      `world` in its helper takes the directory.
      Add the case `A dash next to other characters` of `Name of a sandbox`:
      the gateway lists the sandbox with its name of 19 characters.
      The name is `oshbx-sandbo-<6 hex digits>`, what `sb_name` prints for that directory.
      `openshell sandbox list --names` prints it, and so does `oshbx ls`.
      Verify that the case passes in the job `Test (gateway)`.
      The case is written.
      A run of the job on GitHub is what completes this task.

## 5. The archived changes

- [x] 5.1 In `openspec/changes/archive/2026-12-11-oshbx-core/specs/sandbox-lifecycle/spec.md`,
      replace the block of `Name of a sandbox` with the text of the delta of this change.
      In `openspec/changes/archive/2026-12-17-oshbx-openspec-store-pull/design.md` and `tasks.md`,
      drop the prefix from the name of a sandbox, of a state file, and of an extra checkout.
      In `openspec/changes/archive/2026-12-14-oshbx-prune/design.md`,
      give the pattern of the name of a sandbox in the new style.
      Verify that `vale` passes on the four files.
- [x] 5.2 Verify that the old style is gone from the code, the tests, the documentation and the changes.
      This command exits with status 1 (the brackets keep it from matching this line):
      `grep -rnE '\bosb([-]|$)|[5] of the basenam[e]|[8] of the hash of its path|named with 1[8]' oshbx lib tests plugins docs/src README.md openspec/changes`
      The main spec says the old name until the archive syncs the delta.

## 6. The whole

- [x] 6.1 Verify that `make test` passes and that `hk check --all` passes.

## Workflow follow-up

- Archive the change after `oshbx-openshelld-ci` and `oshbx-local-state` are archived,
  so that the delta of `sandbox-lifecycle` syncs after theirs.
- After the archive, run the command of 5.2 once more, with `openspec/specs` in the place of `openspec/changes`.
