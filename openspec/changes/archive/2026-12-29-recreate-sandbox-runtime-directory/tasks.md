# Tasks

The delta has four scenarios, and each gets a test in `tests/sandbox-lifecycle.bats`.
Each test takes the name of its scenario and of the requirement it belongs to.
The tests come first and fail, then the mock and the code make them pass.

Tasks end with a test or a command.
The unit tests run without Docker and without a gateway.
Group 5 needs both.

## 1. The mock of OpenShell

- [x] 1.1 `tests/bin/openshell`, as decision 2 of the design says.
      `sandbox create` writes the id of the sandbox next to its markers, a fixed UUID or `MOCK_SANDBOX_ID`.
      It also makes `$XDG_RUNTIME_DIR/os-s/s/<id>` when `$XDG_RUNTIME_DIR/os-s` exists.
      `sandbox get` prints `Id: <id>` after `Name:`.
      With `MOCK_SANDBOX_RUNTIME_DIR=1`,
      `sandbox start` fails with the message of the real one when that directory doesn't exist.

      Verify: `make test` passes as before.

## 2. The runtime directory of a sandbox

- [x] 2.1 `tests/sandbox-lifecycle.bats` gets three tests,
      each with `XDG_RUNTIME_DIR` under its temporary folder and `$XDG_RUNTIME_DIR/os-s` made.
      `sandbox-lifecycle: The runtime directory of a sandbox (The directory is gone): oshbx makes it before the start, and the sandbox starts`.
      It sets `MOCK_SANDBOX_RUNTIME_DIR=1` and removes the directory after the create.
      Then it runs `oshbx` on the stopped sandbox.
      `sandbox-lifecycle: The runtime directory of a sandbox (OpenShell keeps no runtime state there): oshbx makes nothing`.
      It removes `$XDG_RUNTIME_DIR/os-s` and checks that nothing appears under `$XDG_RUNTIME_DIR`.
      `sandbox-lifecycle: The runtime directory of a sandbox (The directory exists): oshbx changes nothing in it`.
      It puts a file in the directory and checks that the file is still there after the start.
      The last two pass before the code too: they keep the code from making a directory without the root,
      or from emptying one that exists.

      Verify: `bats -f 'The runtime directory of a sandbox' tests/sandbox-lifecycle.bats` fails the first test
      on the start, and passes the other two.

- [x] 2.2 `sandbox_runtime_dir` in `lib/oshbx/lifecycle.sh`, called in `start_sandbox()` before `osx sandbox start`,
      as decision 1 says, with the `TODO` comment.

      Verify: `bats -f 'The runtime directory of a sandbox' tests/sandbox-lifecycle.bats` passes three times.

- [x] 2.3 `docs/src/troubleshooting.md`: the row of `ERROR: sandbox <name> does not start`, as decision 4 says.

      Verify: `hk check docs/src/troubleshooting.md` passes.

- [x] 2.4 Read `skills/oshbx-config/SKILL.md` against the change.
      No command of the user changes, and the table from a symptom to its cause doesn't need a row.

      Verify by reading that the skill says nothing the change makes wrong.

## 3. The ways out for a sandbox that doesn't start

- [x] 3.1 One test in `tests/sandbox-lifecycle.bats`:
      `sandbox-lifecycle: The ways out when the sandbox doesn't start (It doesn't start): nothing is deleted, and the message gives diagnose and discard, not pull`
      The mock fails the start with `MOCK_SANDBOX_START_FAIL`, and the sandbox has work that wasn't pushed.
      The test checks that the sandbox and its state file stay,
      that the output gives `oshbx diagnose` and `oshbx discard`, and that it doesn't give `oshbx pull`.

      Verify: `bats -f "The ways out when the sandbox doesn't start" tests/sandbox-lifecycle.bats`
      fails on `oshbx pull` in the output.

- [x] 3.2 The message of `recreate_sandbox()` on the reason `sandbox does not start`, as decision 3 says.

      Verify: `bats -f "The ways out when the sandbox doesn't start" tests/sandbox-lifecycle.bats` passes,
      and `bats -f 'Not replaced with unsynced work' tests/sandbox-lifecycle.bats` passes as before.

## 4. On a real gateway

- [x] 4.1 `integration/gateway/runtime-dir.bats` with the test of the scenario *The directory is gone*,
      under its name of the unit tests.
      It makes a sandbox with the helpers of `integration/gateway/test_helper.bash`,
      and reads the id from `openshell sandbox get`.
      Then it moves `$XDG_RUNTIME_DIR/os-s/s/<id>` aside and runs `oshbx` again.
      The sandbox is Ready at the end, and the file ends with `teardown_world`.
      It fails when `$XDG_RUNTIME_DIR/os-s` doesn't exist, since the mock assumes it.

      Verify: `make test-integration` passes.

## 5. The whole

- [x] 5.1 `review` reads the diff.
      It checks each line of the delta against the tests, and the message of decision 3 against the code.
      Fix or answer each finding.
      After three rounds on one, stop and bring the plan.

      Verify by reading that every finding got fixed or answered.

- [x] 5.2 The lint passes: `hk check --all`.

- [x] 5.3 The suite passes: `make test`.

- [x] 5.4 The change validates: `openspec validate recreate-sandbox-runtime-directory --strict`.

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result: `openspec/specs/sandbox-lifecycle/spec.md` contains the two requirements,
  and `openspec validate --all --strict` passes.
- When `oshbx-sync-work` is archived,
  fold the exception of *The ways out when the sandbox doesn't start* into "Not replaced with unsynced work" if wanted.
- When OpenShell makes the directory at a start, remove `sandbox_runtime_dir` in a change of its own.
