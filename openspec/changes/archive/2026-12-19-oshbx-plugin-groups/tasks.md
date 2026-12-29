# Tasks

Each specification has a test file under `tests/`, named after it, and each of its scenarios is a test case.
`packaging`, `portability` and `verification` have none: their deltas change words alone.
`tests/test_helper.bash` has `use_bundled KIND NAME`, `stub_agent` and `agent_binary`,
and `use_bundled agent NAME` is called from most test files.
The tasks edit `README.md`, the pages under `docs/src/`, the tests and the README of each plugin.
The docs are pages.
`plugins.md` has the table of what's bundled, and `writing-a-plugin.md` the anatomy and the hooks.
The rest is in `commands.md`, `configuration.md` and `quick-start.md`.
Each plugin has its own page.
The suite is red from task 1.1 until 1.6 has run.
Each group after that starts with its tests and ends green.
The message and the columns a test asserts are in the scenarios of the delta of its specification.

## 1. The plugins folder and the vocabulary

- [x] 1.1 In `tests/test_helper.bash`, make `use_bundled` take `plugin` or `base` alone.
      Replace `stub_agent` by `stub_harness NAME [CMD...]`, which writes `plugins/NAME/plugin.sh`,
      and rename `agent_binary` to `harness_binary`.
      Rename `tests/bundled-agents.bats` to `tests/bundled-harnesses.bats`.
      In every test file, replace `use_bundled agent NAME` by `use_bundled plugin NAME`.
      Also replace a path under `agents/` by `plugins/`.
      Rewrite each assertion about agent, a kind or a column to the form of the delta of its specification.
      Add the cases "Groups," "No command" and "session_pre runs
      for the chosen harness alone" of the delta of `plugin-api`.
      Also add "Plugins in name order" of `sandbox-image` and "Plugins with rules" of `sandbox-policy`.
      Verify that `grep -rnE "oshbx/agents/|stub_agent|use_bundled agent|agent_binary" tests` exits with status 1,
      and that `bats --print-output-on-failure tests` fails on the rewritten cases.
- [x] 1.2 Move `agents/opencode` and `agents/claude` into `plugins/` with `git mv`.
      In the `plugin.sh` of both, call `oshbx_harness` where they called `oshbx_agent`.
      In the `plugin.sh` of `pass`, `secret-service-linux` and `keychain-macos`, rename the hook to `<name>_credential`,
      with the body as it is.
      Verify that `grep -rnE "oshbx_agent|_secret\b" plugins` exits with status 1 and
      that `hk check plugins/*/plugin.sh` passes.
- [x] 1.3 In `lib/oshbx/plugin.sh`, list `plugins/` alone in `load_plugins`, `enable_plugins`,
      `disable_plugins` and `plugin_list`.
      Add `plugin_group DIR` (design 1), use it for the `TYPE` column, which becomes `GROUP` and says `harness`,
      `credential` or `-`, and store the group of each plugin that loads.
      Replace `oshbx_agent` by `oshbx_harness`, which stores the command in `OSHBX_HARNESS_CMD`.
      Stop a plugin of the `harness` group that didn't register a command, with its name.
      Make `run_hook` default to the one list, and delete `plugin_kind`, `OSHBX_KIND` and `OSHBX_AGENTS`.
      Verify that `hk check lib/oshbx/plugin.sh` passes and
      that `grep -n agents lib/oshbx/plugin.sh` exits with status 1.
- [x] 1.4 In `oshbx`, make the usage say `<harness>`, and make the session,
      `rebuild` and the lock read `OSHBX_HARNESS_CMD`, `HARNESS` and `harness=`.
      Replace `default_agent` by `default_harness`, whose messages say harness.
      Verify that `hk check oshbx` passes.
- [x] 1.5 In `lib/oshbx/lifecycle.sh`, rename `running_agents` to `running_harnesses`,
      make `list_sandboxes` read the harnesses of `plugins/`, and make the messages of lines 304 and 482 say plugin.
      In `lib/oshbx/sync.sh` (393) and `lib/oshbx/diagnose.sh`, say harness.
      In `lib/oshbx/setup.sh`, rename `secret()` to `credential()` and the hook to `credential`,
      with the loop as it is until group 3.
      Verify that `hk check lib/oshbx/*.sh` passes.
- [x] 1.6 In the three completion scripts, read `plugins/` where they read `agents/`,
      and offer a plugin as the first word when its `plugin.sh` has the `oshbx_harness` line.
      In `tests/image.sh`, enable `opencode` and `claude` from `plugins/`.
      In `hk.pkl`, drop the globs of `agents/`.
      Verify that `bats --print-output-on-failure tests` passes, that `hk check --all` passes,
      and that `tests/image.sh` passes where Docker is (CI runs it).
- [x] 1.7 In `README.md` and the pages under `docs/src/`, use the words of design 8 everywhere they apply.
      That covers "Writing a plugin," with its anatomy table, declarations, hooks and variables.
      It also covers the table of what's bundled, the quick start, the command tables, the configuration table,
      the setup prose and the CAUTION.
      In the README of `opencode`, of `claude` and of the provider plugins, and in their pages, say harness.
      The README of `opencode` and of `claude` says that a plugin whose layer replaces the file of a harness sorts
      after it by name.
      Verify that `vale README.md docs/src plugins` passes,
      and that `grep -rnE "(^|[^.])agents/|oshbx_agent|_secret\b|agent=|\bAGENT\b" README.md docs/src plugins` exits
      with status 1.

## 2. The default command

- [x] 2.1 In `tests/configuration.bats`, add a test for each scenario of "The default of a group."
      Do the same for "A default that is off,
      or of another group," "A session lists the harnesses" and "A group's listing."
      Add one for each of "The default command," "The default in the overview," "The settings of config"
      and "Commands without a harness."
      Also add "oshbx never writes there" ("A default set") and "plugins runs before the plugins load"
      (its three scenarios).
      In `tests/command-interface.bats`,
      add "A third word" and "No name" of "The words of the plugins command," and the usage line.
      Verify that `bats --print-output-on-failure tests/configuration.bats tests/command-interface.bats` fails on each
      new case.
- [x] 2.2 In `oshbx`, make `read_config` take `harness` and `credential` into one array by group,
      and make the `plugins` words read those two keys alone.
      Replace `default_harness` by `pick GROUP` (design 4), which a session and `rebuild` call for `harness`.
      Make `plugins GROUP` run `plugin_list GROUP` and `plugins GROUP default NAME` run `plugin_default GROUP NAME`,
      both before `load_plugins`, and make the usage say `plugins [enable|disable NAME... | GROUP [default NAME]]`.
      In `lib/oshbx/plugin.sh`, add `plugin_default`
      (designs 2 and 3), the `DEFAULT` column, and a refusal of a plugin named `harness` or `credential`.
      Verify that `bats --print-output-on-failure tests/configuration.bats tests/command-interface.bats` passes and
      that `hk check oshbx lib/oshbx/plugin.sh` passes.
- [x] 2.3 In `docs/src/configuration.md`,
      document `harness=` and `credential=` and the overview with its `DEFAULT` column.
      In `docs/src/commands.md`, document `oshbx plugins GROUP` and `oshbx plugins GROUP default NAME`.
      In `docs/src/quick-start.md`, add the two commands and a short passage on choosing the defaults.
      Verify that `vale README.md docs/src` passes.

## 3. The credential hook

- [x] 3.1 In `tests/setup.bats`, add the cases of "The credential hook" and "Credential plugins without a default."
      Drop the case of the ask order, and rename every `_secret` definition to `_credential`.
      In `tests/diagnose.bats`, rename the two definitions.
      Verify that `bats --print-output-on-failure tests/setup.bats tests/diagnose.bats` fails on the new cases.
- [x] 3.2 In `lib/oshbx/setup.sh`, make `credential()` call `pick credential` once and ask that plugin alone.
      In `tests/bundled-plugins.bats`, make "(The tool is missing)" of the Keychain say the plugin gives none.
      The exit statuses are as in the delta of `setup`.
      A 1 ends with the command that sets another default.
      In `plugins/keychain-macos/plugin.sh`, return 1 without `security` and drop the message of a next plugin.
      Verify that `bats --print-output-on-failure tests/setup.bats tests/diagnose.bats` passes and
      that `hk check lib/oshbx/setup.sh plugins/keychain-macos/plugin.sh` passes.
- [x] 3.3 In `docs/src/commands.md`, make the setup prose say the default plugin alone.
      In `docs/src/writing-a-plugin.md`, make the row of the `credential` hook say it.
      Say it in `docs/src/plugins.md` and in the pages of the three credential plugins, and in `README.md`.
      Verify that `vale README.md docs/src` passes.

## 4. Disable says what stays

- [x] 4.1 In `tests/configuration.bats`,
      add "The provider stays" of "The disable command," with the provider of the mock present.
      Also add a case where the provider is absent and the line is left out.
      Verify that the first case fails.
- [x] 4.2 In `disable_plugins` of `lib/oshbx/plugin.sh`, once the link is gone,
      ask `osx provider get ID` for a plugin that has a `profile.yaml`.
      Print the note of the delta when the status is 0 (design 6).
      Add a sentence to what `docs/src/commands.md` and `docs/src/plugins.md` say of `disable`.
      Verify that `bats --print-output-on-failure tests/configuration.bats` passes and
      that `vale README.md docs/src` passes.

## 5. The completions

- [x] 5.1 In `tests/shell-completion.bats`, add the cases of the delta.
      One is the first word with a harness the user wrote.
      The others are "The word after plugins," "The word after a group," "The harnesses that are on"
      and "The credential plugins that are on."
      Also add `plugins harness default NAME` in "A word that takes none."
      Add the help texts of `harness`, of `credential` and of `default`, in zsh and fish too.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` fails on each new case.
- [x] 5.2 In the three completion scripts, offer `enable`, `disable`, `harness` and `credential` after `plugins`.
      After a group, offer `default`, and after `default` the plugins of that group that are on.
      Read them from `plugins/` at each completion (design 7).
      Give zsh and fish the help texts.
      Verify that `bats --print-output-on-failure tests/shell-completion.bats` passes and
      that `hk check completions` passes.

## 6. The Purpose lines

- [x] 6.1 In the `## Purpose` of the main specs of `configuration`, `command-interface`, `plugin-api`, `sessions`,
      `diagnose` and `sandbox-image`, say harness or credential plugin where it says agent for the harness.
      Verify that `openspec validate --specs --strict` passes.
- [x] 6.2 In `.styles/config/vocabularies/oshbx/accept.txt`, drop `agent_binary` and `oshbx_agent`,
      and add each identifier that `typos` or `vale` flags, `oshbx_harness` and `stub_harness` for two.
      Search the tree outside `openspec/changes` for `agents/`, `oshbx_agent`, `_secret`, `agent=` and `AGENT`.
      The AI at work keeps the word: in `lib/oshbx/sandbox.AGENTS.md`,
      in the instructions a harness copies in and in the commits of an agent.
      Verify that `bats --print-output-on-failure tests`, `hk check --all` and `tests/image.sh` pass.

## Workflow follow-up

- After the archive, delete the `openspec/specs/bundled-agents/` directory if the archive leaves it.
  Its requirements all moved to `bundled-harnesses`.
- `oshbx-codex-plugin` is archived after this change, with `plugins/codex` calling `oshbx_harness codex`.
- `oshbx-harness-freedom` deltas `bundled-agents` and names `agents/` in its tasks.
  Before it's applied, its delta moves to `bundled-harnesses` and its paths to `plugins/`.
