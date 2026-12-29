# Tasks

Each specification has a test file under `tests/`, named after it,
and each of its scenarios is a test case. bash runs in CI and zsh and fish don't,
so the cases of `tests/shell-completion.bats` run `oshbx.bash` for real and read `_oshbx` and `oshbx.fish` as text.
Task 4.2 loads those two in their shells by hand.

## 1. The bash script and the tests

- [x] 1.1 Write `completions/oshbx.bash`
      (designs 1 to 4 and 6)
      and `tests/shell-completion.bats`: a helper sets `COMP_WORDS` and `COMP_CWORD` to a command line.
      It calls the completion function with stderr dropped and prints `COMPREPLY` sorted.
      Add the bash case of each scenario of “The words offered” and of “An agent linked later”.
      The first word is completed with `stub_agent` for `claude` and `opencode`,
      a directory and a plain file in the current directory.
      Then comes the word after `pull`, and the word after `push`, after an agent and after `pull --force`.
      The last of these take a name of the current directory, `../` and `~/`.
      Also complete the word after `prune`.
      The last case is the word after `ls`, after `--version`, after `prune --volumes`,
      after a directory and after the directory of an agent.
      The last case completes an agent linked after the function ran once.
      Verify that the file passes, with `bats --print-output-on-failure tests/shell-completion.bats`,
      that “The first word” fails when the script lacks a command.
      Also verify that `hk check --all` passes on the script.

## 2. The zsh and the fish scripts

- [x] 2.1 Write `completions/_oshbx` and `completions/oshbx.fish` (designs 1 to 4 and 6).
      Each gets the table of decision 2, and reads the agents from the agents folder at each completed word.
      Add to `tests/shell-completion.bats` the case of “The commands and the options in the completion”:
      read `COMMANDS` from the entry point.
      Assert that each of the three files gives every command, `--force`, `--volumes`, `-v` and `--version`.
      Verify that it passes, that it fails when either file lacks a command, and that `hk check --all` passes.

## 3. The README

- [x] 3.1 In `README.md`, after the steps of Installation, add a short paragraph on shell completion, one line per shell
      (design 7).
      The bash line is `source "$src/completions/oshbx.bash"`.
      Zsh gets `fpath=("$src/completions" $fpath)` before `compinit`.
      For fish, add a link to `oshbx.fish` in `$cfg/fish/completions/`.
      Verify that `hk check --all` passes and that task 4.2 loads each line.

## 4. Checks before the archiving of the change

- [x] 4.1 Run `hk check --all` and `bats --recursive --print-output-on-failure tests`.
      Verify both pass.
- [x] 4.2 In a zsh and a fish, outside CI, load the scripts as the README says.
      Have an agent linked and a directory in the current directory.
      Complete `oshbx `, `oshbx pull `, `oshbx pull --force `, `oshbx prune `,
      `oshbx ls` and `oshbx` followed by the agent's name.
      Verify the words offered are those of the scenarios, and nothing where a scenario gives none.

## Workflow follow-up

- Archive the change once the review of the delta spec ends.
  That merges it into the main specifications.
