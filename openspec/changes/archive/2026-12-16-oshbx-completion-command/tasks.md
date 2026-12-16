# Tasks

## 1. The command

- [x] 1.1 In `oshbx`, move `usage()` above the `source` lines, end `COMMANDS` and the usage line with `completion`,
      and print the script right after `LIB` is set: `completions/oshbx.bash`,
      `completions/_oshbx` or `completions/oshbx.fish` for `bash`, `zsh` or `fish`, then exit with status 0.
      Any other word prints the usage.
      Verify that `hk check oshbx` passes.
- [x] 1.2 In `tests/command-interface.bats`,
      add `completion` to the list that the test of `oshbx --force` without a configuration loops over,
      and append `| oshbx completion bash|zsh|fish` to the usage string that the test of a link asserts.
      Add the tests of "The completion script" and "A word after completion":
      each shell through a link to the entry point, outside any repository and without a configuration file.
      Verify that `mise x -- bats tests/command-interface.bats` passes.

## 2. The completion scripts

- [x] 2.1 In the three scripts of `completions/`, put `completion` after `diagnose`, and offer `bash zsh fish` after it.
      Add the test of "The word after completion" to `tests/shell-completion.bats`.
      Verify that `mise x -- bats tests/shell-completion.bats` passes.

## 3. Staging and CI

- [x] 3.1 Rename `packaging/stage.sh` to `packaging/stage.sh` with `git mv`, keep the staging alone,
      and point both workflows at the new path.
      Verify that `packaging/stage.sh` runs from the checkout and
      that `grep -rn 'stage.sh' .github packaging` doesn't find a line.
- [x] 3.2 In both workflows, replace each `packaging/stage.sh check` with `oshbx --version`,
      and drop `bash-completion zsh fish` from the install steps.
      Verify that `hk check .github/workflows packaging/stage.sh` passes,
      and that the `package` job passes on a pull request.

## 4. The docs

- [x] 4.1 In `README.md`, load the bash script with `source <(oshbx completion bash)`
      and write `oshbx completion fish` to `$cfg/fish/completions/oshbx.fish`.
      The `fpath` line of zsh stays.
      In `docs/reference.md`, add the command to the words that take no directory.
      Verify that `hk check README.md docs/reference.md` passes and
      that `bash -c 'source <(oshbx completion bash) && complete -p oshbx'` prints `complete -F _oshbx oshbx`.

## Workflow follow-up

- Push a pull request and check that the `package` job passes, with the version printed after each install.
- Install the first release on a machine with bash-completion, zsh and fish,
  and complete the first word after `oshbx` in each shell.
