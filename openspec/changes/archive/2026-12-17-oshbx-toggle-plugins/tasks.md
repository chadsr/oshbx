# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
The new functions go in `lib/oshbx/plugin.sh`, beside the loader, and the entry point dispatches them as it does `ls`.
The tasks edit the README and the completion scripts as the working tree holds them,
with the edits that aren't committed.
`tests/shell-completion.bats` reads `COMMANDS` from the entry point, so it fails from task 1.3 until group 2 has run.

## 1. enable and disable

- [x] 1.1 In `tests/configuration.bats`, add a test for each scenario of the delta (designs 4 and 5).
      The requirements are "The enable command" and "The names enable refuses" and "The disable command"
      and "The names disable refuses."
      Each test starts from `common_setup` alone.
      At that point the agents folder and the plugins folder don't exist.
      "Several names" runs `oshbx plugins enable opencode docker pass` with status 0.
      Its output has `==> enabled opencode`, `==> enabled docker` and `==> enabled pass`.
      Each of `agents/opencode`, `plugins/docker` and `plugins/pass` is a link to `$ROOT/<kind>/<name>`.
      The folder `agents/` exists though it didn't before.
      "A name that is not allowed" runs `oshbx plugins enable My_Tool`.
      The status is 1.
      Its output has
      `not a name for an agent or a plugin: My_Tool (a lowercase letter, then lowercase letters, digits and -)`.
      "On already" runs `oshbx plugins enable docker` twice.
      It runs once more with a directory from `write_plugin mine`.
      The status is 0 each time.
      Its last two runs print `==> docker is on already` and `==> mine is on already`.
      "No such name" runs `oshbx plugins enable docker nothere`.
      The status is 1 with `ERROR: no bundled agent or plugin is called nothere (oshbx plugins lists them)`
      as the output.
      `plugins/` doesn't exist.
      "A link whose target is gone" links `$BATS_TEST_TMPDIR/gone` as `plugins/mise`
      and runs `oshbx plugins enable mise`.
      Its status is 1 with `ERROR: plugins/mise is a link whose target is gone: run 'oshbx plugins disable mise' first`
      as the output.
      The link is still there.
      "A file in the way" puts a file at `plugins/docker`.
      Then `oshbx plugins` says `off` for `docker`.
      After that, `oshbx plugins enable docker` has status 1 with `plugins/docker is not a directory`.
      `oshbx plugins disable docker` says `off already`.
      The file is still there.
      "A link" runs `oshbx plugins enable docker` and then `oshbx plugins disable docker`.
      The status is 0 with `==> disabled docker` as the output, and the link is gone.
      "A link whose target is gone" does the same with the dangling link.
      "Off already" runs `oshbx plugins disable podman`: the status is 0 and the output is `==> podman is off already`.
      "A directory of the user's" runs `oshbx plugins enable docker`,
      `write_plugin mine` and `oshbx plugins disable docker mine`.
      Its status is 1.
      The output has
      `ERROR: plugins/mine is a directory, not a link: oshbx leaves it (remove it with: rm -r -- $OSHBX_CFG/plugins/mine)`.
      The link `plugins/docker` is still there.
      Verify that `bats --print-output-on-failure tests/configuration.bats` fails on each new case.
- [x] 1.2 In `lib/oshbx/plugin.sh`, add `enable_plugins NAME...` and `disable_plugins NAME...` (designs 4 and 5).
      Each checks every name before it acts, the rule of a name included.
      A name is an agent when `agents/NAME` is bundled or is an entry of the configuration folder.
      Any other name is a plugin.
      `enable_plugins` ends a name that exists nowhere with
      `ERROR: no bundled agent or plugin is called NAME (oshbx plugins lists them)`.
      A file where the link would go ends with
      `ERROR: KIND/NAME is not a directory: oshbx leaves it (remove it with: rm -- PATH)`.
      A directory there gives `==> NAME is on already`.
      A link whose target is gone ends with
      `ERROR: KIND/NAME is a link whose target is gone: run 'oshbx plugins disable NAME' first`.
      Then come `mkdir -p -- "$OSHBX_CFG/KIND"`,
      `ln -s -- "$OSHBX_ROOT/KIND/NAME" "$OSHBX_CFG/KIND/NAME"` and `==> enabled NAME`.
      `disable_plugins` removes a link of `agents/` or `plugins/` of the configuration folder with `rm --`.
      A link whose target is gone is removed too.
      It prints `==> disabled NAME`.
      A directory ends with
      `ERROR: KIND/NAME is a directory, not a link: oshbx leaves it (remove it with: rm -r -- PATH)`.
      No entry gives `==> NAME is off already`.
      Verify that `hk check lib/oshbx/plugin.sh` passes.
- [x] 1.3 In `oshbx`, make `COMMANDS` (line 66) end with `plugins`,
      and the last line of `usage()` (26-32) with
      `| oshbx completion bash|zsh|fish | oshbx plugins [enable|disable NAME...]` (designs 2 and 3).
      Add `plugins` to the `case` that reads the command (357).
      In the checks of the words (388-389), `plugins` joins `ls | halt | setup | diagnose | prune` in taking no word.
      The exception is the word `enable` or `disable`: one name or more follows, without a leading `-`.
      Anything else is the usage.
      After the block of `halt` (396-399) and before `load_plugins`, run `plugin_list` for `oshbx plugins`.
      Then `enable_plugins "$@"` serves `oshbx plugins enable NAME...`,
      and `disable_plugins "$@"` serves `oshbx plugins disable NAME...`.
      Each is followed by `exit 0`.
      Widen the comment above to say why they run there.
      In `tests/command-interface.bats`, append, after a space,
      `| oshbx plugins [enable|disable NAME...]` to the usage line of line 45.
      Add `'oshbx plugins \[enable|disable NAME\.\.\.\]'` to the pieces of lines 29-31.
      Verify that `bats --print-output-on-failure tests/configuration.bats` passes on the cases of task 1.1,
      that `bats --print-output-on-failure tests/command-interface.bats` passes, and that `hk check oshbx` passes.

## 2. The completions

- [x] 2.1 In `completions/oshbx.bash`, make `cmds` at line 22 end with `completion plugins`.
      Add `plugins) words=(enable disable) ;;` to the branch of `setup | ls | halt | diagnose` (line 61).
      In `tests/shell-completion.bats`, add `'plugins enable docker '`
      and `'plugins disable docker '` to the loop of "A word that takes none" (126-134).
      Add a case for the scenario "The word after plugins" on the model of "The word after completion" (136-145).
      It has `assert_offers "plugins " enable disable`,
      `assert_offers "plugins e" enable` and `assert_offers "plugins disable "`.
      Then a `grep -c` counts the line by which each of `_oshbx` and `oshbx.fish` offers `enable` and `disable`
      after `plugins`.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` passes, that it failed before this task,
      and that `hk check completions/oshbx.bash` passes.
- [x] 2.2 Give `_oshbx` and `oshbx.fish` a help text a command (design 9).
      In `completions/_oshbx`, turn `cmds` at line 6 into a list for `_describe`.
      It has one command a line, in the order of `COMMANDS`, each as `'command:help text'`.
      At the first word (line 20), `_describe 'command' cmds` replaces `compadd -a cmds`, and `compadd -a agents` stays.
      Add `subcmds`, a list of the same form with `enable` and `disable`,
      and `plugins) _describe 'command' subcmds ;;` to the branch of `setup | ls | halt | diagnose` (line 36).
      In `completions/oshbx.fish`, replace the list of the first word, at line 52, by `-a '(__fish_oshbx_commands)'`.
      That function prints a command and its text a line with `printf "%s\t%s\n"`.
      The pairs come in the order of `COMMANDS`, one a line indented eight spaces.
      Add `__fish_oshbx_plugins`, which does the same for `enable` and `disable`,
      and `complete -c oshbx -n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins)'`.
      The texts are the Action column of the command tables of the README, and no text holds a colon.
      The elements are these.
      `'push:push the working tree into the sandbox'` and `'pull:merge sandbox changes back into the working tree'`.
      `'stop:pull, then stop the sandbox'` and `'rebuild:rebuild the image and recreate the sandbox'`.
      `'discard:remove the sandbox, keeping unpulled changes under a git ref'`
      and `'prune:delete stopped sandboxes without unsynced work'`.
      `'setup:configure OpenShell profiles and providers'`,
      `'ls:list oshbx sandboxes'` and `'halt:stop all idle sandboxes'`.
      `'diagnose:check host, gateway, profile, and config prerequisites'`
      and `'completion:print the completion script of bash, zsh or fish'`.
      `'plugins:list, enable or disable the bundled agents and plugins'` is one too.
      For `subcmds` the elements are `'enable:turn agents or plugins on'` and `'disable:turn agents or plugins off'`.
      In `tests/shell-completion.bats`, make the case of "Completion scripts" on the commands (147-169) read the
      commands of the first word of each script.
      It asserts that they equal `COMMANDS`, in their order.
      They come from the `cmds` line of `oshbx.bash`,
      from the `cmds` array of `_oshbx` and from the pairs of `__fish_oshbx_commands`.
      Each is read with a `sed`.
      Add a case for each scenario of the requirement `The help text of the commands`.
      The pairs `word<TAB>text` of `_oshbx`, read with a `sed`,
      are the same sixteen lines as those of the two functions of `oshbx.fish`.
      `plugins` has its text above, and `enable` and `disable` have theirs.
      `oshbx.bash` holds none of the texts.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` passes and
      that `hk check --all` passes on the two scripts.

## 3. The overview, and the commands before the loader

- [x] 3.1 In `tests/configuration.bats`, add a test for each scenario of the delta.
      The requirements are "Bundled agents and plugins are off until enabled" and "The overview" and "plugins runs
      before the plugins load."
      Add one for the scenario "Enable and disable" of the requirement "oshbx never writes there" too
      (designs 1, 3 and 6).
      Match the columns of the overview with a regexp on blanks, as `^plugin +on +docker +bundled$`.
      "Nothing in the folder" runs `oshbx plugins` after `common_setup` alone, with status 0.
      The first line is `TYPE    ON    NAME                    FROM`.
      Its output has `agent   off   claude                  bundled`, and no line has ` on `.
      "Enabled" runs `ready proj`, removes `plugins/docker`,
      then runs `oshbx plugins enable docker` and `oshbx "$d" diagnose`.
      The link points to `$ROOT/plugins/docker`, and the output has `ok    docker`.
      "On and off" runs `oshbx plugins enable docker` and `write_plugin mine`, then `oshbx plugins`.
      The output has the line of `docker` with `on` and `bundled`.
      It also has the line of `mine` with `on` and `$OSHBX_CFG/plugins/mine`.
      `podman` has its line with `off` and `bundled`.
      "The order" reads the names of the `agent` lines and of the `plugin` lines with `awk`.
      The agents come first, and each list equals its sort.
      "Enable and disable" takes `snapshot "$XDG_CONFIG_HOME"` before.
      It runs `oshbx plugins enable docker` and `oshbx plugins disable docker`.
      After that, it checks that the snapshot after lacks only the line of the folder `oshbx/plugins`.
      "A plugin that fails to load" makes a directory whose `plugin.sh` contains the words `if then` and links it
      as `plugins/broken`.
      It checks that `oshbx "$BATS_TEST_TMPDIR" pull` fails.
      Then `oshbx plugins disable broken` has status 0, and the link is gone.
      "A setting that stops oshbx" writes `aget=claude` to `config`, and `oshbx plugins` has status 0.
      One more case copies `oshbx` and `lib/oshbx` to a folder, as "Version from a release archive" does
      (`tests/command-interface.bats` 309-320).
      Then `bash SRC/oshbx plugins` prints the header alone with status 0.
      `bash SRC/oshbx plugins enable docker` has status 1 with
      `ERROR: no bundled agent or plugin is called docker (oshbx plugins lists them)`.
      Verify that `bats --print-output-on-failure tests/configuration.bats` fails on the cases of the overview.
- [x] 3.2 In `lib/oshbx/plugin.sh`, add `plugin_list` (design 6).
      It prints the header `TYPE    ON    NAME                    FROM` with `printf '%-7s %-5s %-24s %s\n'`.
      Then it prints a line for each name of `$OSHBX_ROOT/agents` and `$OSHBX_CFG/agents`.
      It prints a line for each name of `$OSHBX_ROOT/plugins` and `$OSHBX_CFG/plugins` too,
      each kind in name order and a name once.
      A line says `on` when the configuration folder has the entry, and `off` otherwise.
      `FROM` is `bundled` for one that's off and for a link whose `readlink -f` is `$OSHBX_ROOT/KIND/NAME`,
      and the path of the entry otherwise.
      The `readlink -f` of BSD needs the target to exist.
      An entry whose target is gone then gives its path.
      Ask for the canonical path of an entry alone that exists.
      Verify that `bats --print-output-on-failure tests/configuration.bats` passes,
      and that `hk check lib/oshbx/plugin.sh` passes.

## 4. The words of `plugins`

- [x] 4.1 In `tests/command-interface.bats`,
      make the test `A command that needs no repository` (69-81) run `plugins` too.
      Also run `plugins disable opencode` and `plugins enable nothere` outside any repository,
      without `not a git repository`.
      Add a test for each scenario of "The words of the plugins command."
      "A word that is no subcommand" runs `oshbx plugins list` and `oshbx plugins some-directory`.
      The scenario "No name" runs `oshbx plugins enable`, `oshbx plugins disable`,
      `oshbx plugins enable --force` and `oshbx plugins disable docker --force`.
      Each prints the usage to stderr with status 1, and no sandbox is called.
      Verify that `bats --print-output-on-failure tests/command-interface.bats` passes,
      and that the new cases fail while `plugins` is missing from the list of line 389 of `oshbx`.
- [x] 4.2 In `tests/plugin-api.bats`, extend the test `The plugin file only declares (Two commands skip it)` (65-76).
      Run `plugins`, `plugins enable opencode` and `plugins disable opencode` with the plugin of `write_plugin mine` on.
      The marker must not exist after each of them.
      Rename its case to `ls, halt and plugins skip it`
      and its description to `ls, halt and plugins source no plugin.sh`.
      Verify that `bats --print-output-on-failure tests/plugin-api.bats` passes.

## 5. The remedies

- [x] 5.1 In `tests/configuration.bats`, make "No agent can be chosen
      (None on)"
      (178-190) assert the line `ERROR: no agent is on: run 'oshbx plugins enable <agent>'`,
      and end its name with `oshbx stops and says to run oshbx plugins enable`.
      Make "The agent named in config (Named and not on)" (144-152) assert `run 'oshbx plugins enable claude'`.
      Make "A link whose target is gone" (105-114) assert `oshbx plugins disable mise`, and "Driverless mode:
      template= with plugins/docker is refused" (359-370) assert `oshbx plugins disable docker`.
      In `tests/diagnose.bats`, make "No agent on
      (None on)"
      (150-158) assert the whole line `FAIL  agent: none is on; run 'oshbx plugins enable <agent>'`
      and end its name with `says to run oshbx plugins enable`.
      Make line 86 assert the whole line
      `FAIL  compute driver of the gateway: the gateway runs podman, and plugins/docker is for docker: set compute_driver = "docker" in gateway.toml, or switch plugins (run 'oshbx plugins disable docker', then 'oshbx plugins enable <plugin>')`.
      Verify that `bats --print-output-on-failure tests/configuration.bats`
      and `bats --print-output-on-failure tests/diagnose.bats` fail on these assertions.
- [x] 5.2 Change the remedies (design 8).
      In `oshbx`, the message that no agent is on (179) is one line,
      `no agent is on: run 'oshbx plugins enable <agent>'`.
      The message about the agent that `config` sets (182-183) says
      `run 'oshbx plugins enable NAME', or change agent= in`.
      In `lib/oshbx/diagnose.sh`, the line that no agent is on (50-52) says the same with `FAIL  agent:` in front.
      The line of a missing driver (61-64) ends with `run 'oshbx plugins enable <plugin>', or set from= or template=`.
      `gateway_driver_mismatch` (25) says
      `or switch plugins (run 'oshbx plugins disable DRIVER', then 'oshbx plugins enable <plugin>')`.
      That message is there because a second driver plugin that is on stops every command.
      In `lib/oshbx/lifecycle.sh`, the two messages of a missing driver (397-402) end with
      `run 'oshbx plugins enable <plugin>', or set from= or template=`.
      The one of a volume (411-412) ends with `run 'oshbx plugins enable <plugin>'` in place of the folder of the
      repository.
      In `lib/oshbx/plugin.sh`, a link whose target is gone (19) says
      `Restore the directory it points to, or run 'oshbx plugins disable NAME'`.
      Line 66 covers two drivers that are on.
      It says `(turn one off: run 'oshbx plugins disable NAME')`.
      In `lib/oshbx/compute_driver.sh`, `template=` with a driver plugin
      (21 and 263) says `(run 'oshbx plugins disable NAME' to use an OpenShell template)`.
      The other line says `(run 'oshbx plugins disable NAME' to use a template)`.
      The first clause of each message stays as it is, and each message is one short sentence.
      Verify that `bats --print-output-on-failure tests/configuration.bats`
      and `bats --print-output-on-failure tests/diagnose.bats` pass, and that `hk check` passes on the five files.

## 6. The documentation and the Purpose

- [x] 6.1 In `README.md`, replace the sentence before the setup block (106) and the block (108-121).
      The sentence says to turn the agents and plugins on with `oshbx plugins enable`,
      which links a bundled one into the configuration folder.
      It adds that `oshbx plugins` lists each bundled one and each one of the folder with `on` or `off`.
      It ends with `oshbx plugins disable NAME`, which turns one off.
      The block keeps its `src`, `cfg`, the `mkdir -p` of the profiles and the copy of the profile.
      It also keeps `pass insert` with its comment and the last line.
      In place of the `mkdir -p` of `agents` and `plugins` and the three `ln -s`,
      it runs `oshbx plugins enable opencode docker pass`.
      Add a row for `oshbx plugins [enable|disable NAME...]` to the table of the commands
      that take no directory (166-173).
      Its action is that of the help text (task 2.2).
      The Action column of the two tables stays as it is, since the help texts of task 2.2 are worded after it.
      In "Writing a plugin" (185-186), say that an agent or a plugin is a directory there, or a link to one.
      Also say that `oshbx plugins enable` makes the link for a bundled one.
      Verify that `hk check README.md` passes.

- [x] 6.2 In `docs/reference.md`, replace the paragraph under the table of the configuration folder (31-34) with one
      that says:

      - Each entry of `agents/` and `plugins/` is on, a directory or a link to one.
      - The bundled ones are off until `oshbx plugins enable NAME...` links one there.
      - `oshbx plugins disable NAME...` removes that link alone, so a directory of the user's stays.
      - `oshbx plugins` prints a line for each with its kind, `on` or `off`, its name and `bundled` or the path of the entry.

      oshbx writes nothing else in the folder.
      Add `oshbx plugins` to the commands that take no directory (79-80),
      and say that `oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` take names and no directory.
      In "Writing a plugin" (469), say that the entry can be a link,
      which `oshbx plugins enable` makes for a bundled one.
      Verify that `hk check docs/reference.md` passes.

- [x] 6.3 In `openspec/specs/configuration/spec.md`,
      make the Purpose say that the document covers how a bundled agent or plugin is turned on and off too.
      A delta ignores the Purpose of a capability that exists, so this edit goes to the main spec by hand.
      Verify that `hk check openspec/specs/configuration/spec.md` passes.

## 7. Checks

- [x] 7.1 Verify that `bats --print-output-on-failure tests` passes and that `hk check --all` passes.

## Workflow follow-up

- If `oshbx-keyring-plugin` lands after task 6.1,
  its comment after `pass insert` and its two rows of the table go into the README.
  They go in as they are.
  If `oshbx-anthropic-profile` lands after it too, its link of `agents/claude` in the snippet goes in as well.
- Outside CI, in a zsh and a fish, complete `oshbx <TAB>` and `oshbx plugins <TAB>`.
  Also complete `oshbx plugins enable <TAB>` and `oshbx plugins enable docker <TAB>`.
  List the first word and the word after `plugins`.
  Each command shows its help text.
  `plugins` is offered at the first word alone, and `enable` and `disable` after `plugins` alone.
- On a machine with a real install, from a package or from the tarball, run `oshbx plugins`,
  `oshbx plugins enable opencode`, `oshbx plugins`, `oshbx plugins disable opencode` and `oshbx plugins`;
  on macOS as well, for `ln -s` and `readlink -f`.
  Move the tree away and check that `oshbx plugins` still runs and that a session says to run `oshbx plugins disable`.
- Archive the change once the tasks are complete and the review of the delta specs ends.
