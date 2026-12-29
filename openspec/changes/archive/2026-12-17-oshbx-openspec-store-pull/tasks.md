# Tasks

The mock has one root for the sandboxes.
A test of several sandboxes that sync one checkout gives the checkout a directory of its own in each sandbox.
The plugin of the test derives the directory from the project.

## 1. The pull from the directory of a checkout

- [x] 1.1 In `lib/oshbx/sync.sh`, add two functions after `pull_all` (decisions 2 to 6).
      `checkout_holders` prints each state file `*.env` whose `dir=` is `$1`
      and whose name is `<sandbox>.<plugin>-<id>.env`, with the pattern of a sandbox's name.
      `pull_holder` is a subshell that takes one of them.
      It returns 0 before it takes a lock when `base_tree` is empty in that file.
      `pull` would only say then that nothing was pushed into the sandbox.
      It reads the sandbox from the name of the file and the target with `checkout_target`,
      which returns 1 when `target=` is missing.
      It takes the sync lock of that sandbox, and exits with 1 when another command has held it for a minute.
      It sets `TOP` (the project of the sandbox, from its own state file, else the directory).
      It reads the phase of the sandbox once, then pulls through `in_checkout`.
      It sets `GONE` when `in_checkout` returns 4, and counts that as a failure, since the sandbox is gone then.
      It stops the sandbox only when it read the phase and the phase was one other than Ready.
      When it fails, it prints the line of decision 6, which gives the project of the sandbox.
      Verify that `hk check lib/oshbx/sync.sh` passes.
- [x] 1.2 In `oshbx`, in the case over `push | pull | rebuild | discard`, for `pull` alone and before `sync_lock`,
      call `work_dir`, as `pull_all` does,
      and read the state files that `checkout_holders "$TOP"` prints into an array with `mapfile`.
      Pull from them one after the other, and keep status 1 when one of them failed.
      Exit with that status when the array isn't empty and the directory has no state file of its own.
      Only `cleanup` is trapped then.
      Otherwise go on as before, with `sync_lock` first and the EXIT trap after it,
      and end the branch with `pull_all || rc=1` and `exit "$rc"` (decisions 3, 5 and 7).
      Verify that `hk check oshbx` passes.
- [x] 1.3 In `tests/extra-checkouts.bats`, add the tests of the scenarios of `extra-checkouts` and of decision 5.
      With two projects that sync one checkout, and edits in both sandboxes,
      the test "Sandboxes that sync the checkout" checks that both come back.
      It also checks that neither project is pulled.
      The test "A directory with a sandbox of its own" checks that both sandboxes are pulled.
      For "A sandbox that runs" hold a session lock on descriptor 8 and remove the `.stopped` marker.
      Check that the checkout is pulled and that `openshell sandbox stop` is never called.
      In "A sandbox that was stopped" the output has `sandbox start` and then `sandbox stop`.
      The test "One of two fails" removes the `target=` line from the state file of one sandbox.
      The other sandbox is pulled.
      The status is 1, and the output gives the project of the sandbox that failed.
      For "A sandbox that is busy" hold the sync lock of one sandbox on descriptor 7.
      Replace `sleep` with `agent_binary sleep 'exit 0'`, as `tests/sessions.bats` does.
      The pull from the other sandbox still runs.
      The status is 1, and the output gives the project of the busy sandbox.
      With `MOCK_SANDBOX_START_FAIL=1` the test "The message gives the project" has status 1.
      Its output has `oshbx discard` with the project and without the checkout.
      Last, the test "Stop in the directory of a checkout" checks that `oshbx stop` there doesn't stop a sandbox.
      Verify that `bats --print-output-on-failure tests/extra-checkouts.bats` passes.
- [x] 1.4 In the section "Extra checkouts" of `docs/reference.md`,
      say what `oshbx pull` does in the directory of an extra checkout on the host.
      It pulls the checkout from the sandboxes that sync it and leaves each as it found it.
      The other commands there act on a sandbox of the directory's own.
      Verify that `hk check docs/reference.md` passes.

## 2. The registration of a store in the sandbox

- [x] 2.1 In `plugins/openspec/plugin.sh`,
      make `openspec_push_all_post` run `openspec store register "$target" --id "$id" --yes` (decision 9).
      In `tests/bin/openspec`, make the mock fail, as it does for an unsupported command,
      a `store register` without `--yes` or without `--id`.
      In `tests/bundled-plugins.bats`, change the line
      that the test "A declared store" asserts in the log of the mock to the new command.
      Its store lacks `.openspec-store/`, so it covers the scenario of a store without identity metadata.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 2.2 In `plugins/openspec/README.md`,
      say in "The store a repository declares" that `oshbx pull` brings its edits back too.
      This is for a pull on the host, in the directory of the store.
      Say in "The configuration of the host" that each store is registered with its id and with confirmation.
      Verify that `hk check plugins/openspec/README.md` passes.

## 3. Checks

- [x] 3.1 Verify that `bats --print-output-on-failure tests` passes and that `hk check --all` passes.

## Workflow follow-up

- With a real sandbox, open a repository that declares a store and let the agent edit the store.
  Then run `oshbx pull` in the directory of the store while the session runs, and after it ended.
- With a store that ignores `.openspec-store/` on the host, open a repository that declares it.
  The push must not warn about the registration, and `openspec context` must run in the sandbox.
- Archive the change once the tasks are complete.
