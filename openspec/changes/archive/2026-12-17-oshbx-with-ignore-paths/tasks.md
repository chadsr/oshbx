# Tasks

Each scenario the deltas add or change is a test case in `tests/<specification>.bats`.
The mock `tests/bin/openshell` stays as it is.
Its upload copies the whole stage.
The `sandbox exec` of the mock runs `prepare` with a real git in the directory that stands for the sandbox.

## 1. The option

- [x] 1.1 In `oshbx`, read the pairs `--with PATH` and `-w PATH` where the entry point reads `pull --force`:
      for a session and for `push` alone, as many as are given (decision 6).
      A path that isn't there, in the directory oshbx runs in, stops oshbx with the path in its message.
      Keep the paths in `WITH`, as absolute paths.
      A command word after a pair, and `--with` or `-w` without a path, print the usage.
      Make `usage()` name `oshbx [--with PATH]... [dir]`,
      `oshbx [--with PATH]... <agent> [dir]` and `oshbx push [--with PATH]... [dir]`,
      with `push` apart from `pull|stop|rebuild|discard`.
      Verify that `hk check oshbx` passes.
- [x] 1.2 In `tests/command-interface.bats`, bring the tests of "Usage" up to the new usage line,
      and add to "An option elsewhere" the cases `oshbx pull --with .env`, `oshbx claude --with .env`,
      `oshbx --with .env push` and `oshbx --with`.
      Add the tests of "The with option" as follows.
      The test "Repeatable" checks that both paths go in.
      The test "Before the words of a session" checks that the agent runs after a push that sent the path.
      The test "Relative to where oshbx runs" checks that `pkg/local.env` goes in at that path, from `pkg`.
      Verify that `bats --print-output-on-failure tests/command-interface.bats` passes.
- [x] 1.3 In `oshbx`, don't check that the value of `--with` is there when it holds a wildcard (decision 3).
      In `tests/command-interface.bats`, add the test of "A pattern" to "The with option":
      the push before the agent sends `secrets/one.pem`, and the agent runs.
      Verify that `bats --print-output-on-failure tests/command-interface.bats` and `hk check oshbx` pass.

## 2. The push sends the paths

- [x] 2.1 In `lib/oshbx/sync.sh`, make `push` build the list of the paths before `start_sandbox` (decisions 1, 2 and 4).
      It reads `oshbx.with` with `git config --local --get-all`, then takes `WITH`.
      A path of the key that isn't there stops oshbx with the path
      and `git config --local --unset oshbx.with <path>` in its message.
      A path that isn't there, or a directory whose top level isn't the checkout, makes git fail.
      Then oshbx gives the path as outside the repository.
      With the top level as the working directory, an absolute path becomes relative to it.
      `rev-parse --show-prefix` of its directory and the name of the path give it.
      Leave the result in `WITH_PATHS`, and pass it to `rsh prepare` after the object format.
      In `stage_dir`, for the top level alone, add to `listed` and to `repos` what git lists.
      The command is `git ls-files -z --others --ignored --exclude-standard -- <paths>` (decision 3).
      In `in_checkout`, empty `WITH` next to `SKIP_PUSH_HOOKS`.
      Verify that `hk check lib/oshbx/sync.sh` passes.
- [x] 2.2 In `lib/oshbx/sandbox.sh`, make `prepare` take the paths after its four arguments,
      and write each as `/<path>` into `.git/info/exclude` of the checkout, once (decision 5).
      Verify that `hk check lib/oshbx/sandbox.sh` passes.
- [x] 2.3 In `tests/push.bats`, keep "An ignored file stays home" as it is and add the tests of the new requirements.
      Add a test per scenario of "The ignored paths a push sends" except the two that task 2.5 adds.
      The test "A link" checks that the link is a link in the sandbox too.
      The test "A repository below an ignored directory" checks that its files go in without a `.git`.
      For the requirement "The sandbox's checkout ignores a sent path," the test configuration gets a
      `core.excludesFile` at a file that ignores the path.
      Then check that `git status` in the sandbox's checkout doesn't list the path after the push.
      Check that each case of the requirement "A push stops on a path it can't send" fails with the path in its output.
      Check that the case of the key gives the `--unset` command,
      and that `$MOCK_LOG` has no `sandbox upload` for any of them.
      For the requirement "A sent path stays in the sandbox," check that a second push without `--with` leaves the file.
      Also check that a push with it sends the new content.
      Verify that `bats --print-output-on-failure tests/push.bats` passes.
- [x] 2.4 In `tests/configuration.bats`,
      add the tests of the requirement "The paths a repository's pushes send" as follows.
      The test "Several paths" checks that both paths go in.
      The test "Local alone" sets `oshbx.with` in the global configuration of the test alone and checks
      that nothing goes in for it.
      The test "Relative to the top level" runs the push from `pkg` and checks that `.env` goes in at the top level.
      The test "oshbx leaves the configuration alone" compares `.git/config` before and after a session.
      Verify that `bats --print-output-on-failure tests/configuration.bats` passes.
- [x] 2.5 In `tests/extra-checkouts.bats`, add the two tests of "The ignored paths a push sends" about extra checkouts.
      The test "The project alone" checks that `--with` doesn't reach the extra checkout.
      The test "An extra checkout with paths of its own" checks that its path goes there and nowhere else.
      Verify that `bats --print-output-on-failure tests/extra-checkouts.bats` passes.
- [x] 2.6 In `docs/reference.md`, say in "Pushes" that a gitignored path goes in when it is named.
      `oshbx --with PATH`, or `-w PATH`, is repeatable and is for that push alone.
      `git config --local --add oshbx.with PATH` is for every push of the repository.
      To take paths out, use `git config --local --unset oshbx.with PATH` and `--unset-all oshbx.with`.
      Say that the path is relative to where oshbx runs for the flag, and to the top level for the key.
      The checkout in the sandbox ignores it.
      A push stops when the path isn't there.
      Once sent, the path remains until oshbx replaces the sandbox.
      Say in "The limits of the pull" that a path a push sent isn't brought back either.
      Say in "Limits" that gitignored paths are synced when a push sends them with `--with` or `oshbx.with`.
      Add `oshbx.with` to the table "Other places" of "The configuration folder":
      the local git configuration of the repository.
      Verify that `hk check docs/reference.md` passes.
- [x] 2.7 In `README.md`, say under the table of the commands that act on a repository that gitignored files stay home.
      Then say how to send one.
      `oshbx --with PATH`, or `-w PATH`, is repeatable and is for that push alone.
      `git config --local --add oshbx.with PATH` is for every push of the repository.
      Point at "Pushes" in the reference.
      Verify that `hk check README.md` passes.
- [x] 2.8 In `lib/oshbx/sync.sh`, make `with_path` refuse the repository itself and `..` (decision 4).
      Read a name with a wildcard as a pattern.
      Refuse a pattern that is wildcards alone, and one under which git doesn't ignore a path.
      Also refuse one that matches a directory and nothing below it.
      List each pattern on its own, so that the message names it.
      Read each listing through a pipe, so that a failure of git stops the push.
      Give git each name as `:(literal)<path>` and each pattern as `:(glob)<pattern>` (decision 3).
      In `with_paths`, list what git ignores under them twice (decisions 3 and 5).
      The files go in `WITH_SENT`, for `stage_dir`.
      With `--directory`, the same go in `WITH_HIDDEN`, for `rsh prepare`.
      Make `stage_dir` read `WITH_SENT` where it lists, and pass `WITH_HIDDEN` to `rsh prepare`.
      `lib/oshbx/sandbox.sh` stays as it is.
      Verify that `hk check lib/oshbx/sync.sh` passes.
- [x] 2.9 In `tests/push.bats`, add the tests of the scenarios that the delta of `push` has gained since task 2.3.
      The names of the tests are those of the scenarios.
      A pattern sends the files of its directory alone, and `**/` sends the directories below.
      The test of a name that starts with `:` checks that it goes in as written.
      For an untracked path that git doesn't ignore, check that `git status` in the sandbox lists it.
      Also check that an edit the agent makes to it comes back with a pull.
      For a directory ignored in part check that only its ignored files get a line.
      The refusals are `..`, `.`, a pattern of wildcards alone,
      one without a match and one that matches a directory and nothing below it.
      For each refusal check that `$MOCK_LOG` has no `sandbox upload`.
      Verify that `bats --print-output-on-failure tests/push.bats` passes.
- [x] 2.10 In `tests/configuration.bats`,
      add the tests of "The repository itself" and "A pattern" to "The paths a repository's pushes send" as follows.
      The test "The repository itself" checks that the output has `git config --local --unset oshbx.with .`.
      The test "A pattern" adds a file that git ignores after the key was set, and checks that the next push sends it.
      Verify that `bats --print-output-on-failure tests/configuration.bats` passes.
- [x] 2.11 In `README.md`, correct the sentence on where `--with` goes,
      with `oshbx push --with .env` and `oshbx --with .env claude` as the examples.
      `oshbx --with .env push` prints the usage.
      Say that a path is inside the repository and that `.` is refused.
      Say that a pattern in quotes goes in as in a shell.
      In "Pushes" of `docs/reference.md`,
      say the same in the paragraph on a path that goes in when the command names it.
      Say that git reads a pattern as a shell glob, so it goes in quotes.
      Say that `*` stays in its directory.
      Say that `**/` matches the directories below.
      Say that a push stops on the repository itself.
      Say that it stops on a pattern that is wildcards alone, without a match,
      or that matches a directory and nothing below it.
      Verify that `hk check README.md docs/reference.md` passes.

## 3. The pull and a session that joins

- [x] 3.1 In `tests/pull.bats`, add the test of the scenario "A path a push sent" of "Ignored paths aren't pulled."
      The agent edits the file in the sandbox.
      The pull that follows applies none of that edit and lists none of the path.
      The host keeps its file as it was.
      Verify that `bats --print-output-on-failure tests/pull.bats` passes.
- [x] 3.2 In `oshbx`, in the branch of a session that joins, print one warning when `WITH` isn't empty.
      It comes before the agent starts (decision 7).
      In `tests/sessions.bats`, add the test of the scenario "With the with flag" of "Joining a running sandbox."
      The output has the warning, `$MOCK_LOG` has no `sandbox upload`, and the agent runs.
      Verify that `bats --print-output-on-failure tests/sessions.bats` and `hk check oshbx` pass.

## 4. The completions

- [x] 4.1 In the three scripts of `completions/`,
      drop every pair `--with PATH` or `-w PATH` before the words the script looks at.
      Offer `--with` and `-w` at the first word and after `push`.
      Leave the value of the flag to the shell, which completes files (decision 8).
      In `tests/shell-completion.bats`, make "The first word" offer `-w` and `--with`.
      Take `push` out of the list of "A directory word," because directories aren't the only words
      after `push` any more.
      Add a test per scenario that the delta adds to the requirement "The words offered" in that file.
      The test of "Completion scripts" that looks for every command and option in the three scripts looks for `--with`
      and `-w` as well.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` passes and
      that `hk check completions` passes.
- [x] 4.2 In `completions/oshbx.fish`, let the shell complete the files in the value of `--with`.
      The line `complete -c oshbx -f` turns that off for the whole command,
      and the condition of the flag is false there.
      In `completions/_oshbx`, end with `_files; return`, so that a value without a matching file doesn't offer agents.
      In `tests/shell-completion.bats`, make "The value of with" look for the new lines of both scripts,
      since neither shell runs in the checks.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` and `hk check completions` pass.

## 5. Checks

- [x] 5.1 Verify that `bats --recursive --print-output-on-failure tests` passes and that `hk check --all` passes.
- [x] 5.2 After the tasks above, verify that `bats --recursive --print-output-on-failure tests` passes and
      that `hk check` passes on the files they touch.

## Workflow follow-up

- By hand, with a real sandbox: start a session with `oshbx --with .env`.
  Check that the file is in the checkout and that `git status` there doesn't list it.
  Edit it in the sandbox and end the session: the file on the host is as it was.
  Start again without `--with`: the file is still there.
  Add the key with `git config --local --add oshbx.with .env`: every push sends it.
  Run `oshbx rebuild`: the next push doesn't send it.
- Try a pattern by hand: `oshbx --with 'certs/*.pem'` sends those files alone,
  and `oshbx --with .` stops before the sandbox starts.
- Archive the change once the tasks are complete.
