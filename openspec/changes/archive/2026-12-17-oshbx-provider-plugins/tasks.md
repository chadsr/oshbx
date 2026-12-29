# Tasks

The core changes are in `lib/oshbx/setup.sh`, `lib/oshbx/plugin.sh` and three messages.
A provider plugin has two files, `profile.yaml` and `README.md` (design 5 and 7).
The tests with the mock go next to those of the setup and of `pass`, and the gateway checks are in the follow-up.

## 1. The core

- [x] 1.1 In `lib/oshbx/plugin.sh`, make `profile.yaml` the fifth file that `load_plugin()` accepts (design 1).
      The message of a plugin that has none lists the five:
      `the plugin NAME in DIR has no plugin.sh, image/, network.yaml, sandbox.sh or profile.yaml`.
      In `tests/plugin-api.bats`, widen “The smallest plugin” to a `profile.yaml` and update the message
      that “Optional plugin.sh” asserts.
      Add “A plugin that a profile alone doesn't make.”
      A directory with a file that is none of the five stops `oshbx` with that message.
      In the same function, stop a plugin that has the name of an agent that is on (design 1).
      It must not take the place of the agent in `OSHBX_DIR`.
      The message is `the plugin NAME in DIR has the name of an agent that is on: DIR`.
      Add “A plugin named as an agent”: an agent and a plugin of one name stop `oshbx` with that message.
      Verify that `bats --print-output-on-failure tests/plugin-api.bats` passes.
- [x] 1.2 In `lib/oshbx/setup.sh`, add `profile_files()`, which fills `PROFILE_FILES` with the `*.yaml` of the folder,
      sorted.
      The `profile.yaml` of each plugin that is on follows (design 2).
      `profiles()` calls it and says, with no profile,
      `no profiles found in DIR: turn on a plugin that brings one with 'oshbx plugins enable <provider>', or copy a profile there`.
      `diagnose()` in `lib/oshbx/diagnose.sh` calls it in place of the glob it repeats, and its line becomes
      `FAIL  profiles: none in DIR; turn on a plugin that brings one with 'oshbx plugins enable <provider>' or copy a profile there, and run 'oshbx setup'`.
      The message of `preflight()` in `lib/oshbx/lifecycle.sh` says
      `a profile in DIR or of a plugin changed or was added since the last setup`.
      Update the tests that assert the old lines,
      among them “No profile” in `tests/setup.bats` and “Changed since the setup” in `tests/diagnose.bats`.
      Any that grep finds get the same update.
      Also add “No profile” of diagnose.
      In `docs/reference.md`, add `profile.yaml` to the table of the files of a plugin.
      It is a provider profile of OpenShell that `oshbx setup` reads with the profiles of the folder.
      A `profile.yaml` alone makes a plugin.
      Say in the prose of setup and of diagnose what a profile is.
      It is a file of the folder or the `profile.yaml` of a plugin that is on.
      Verify that `bats --print-output-on-failure tests/setup.bats tests/diagnose.bats tests/sandbox-lifecycle.bats`
      passes, and that `hk check lib/oshbx/setup.sh lib/oshbx/diagnose.sh lib/oshbx/lifecycle.sh docs/reference.md`
      passes.
- [x] 1.3 In `profiles()`, stop before any call to OpenShell when two profiles have one `id` (design 3).
      The message is
      `two profiles have the id ID: FILE and FILE; delete a file of the folder, or run 'oshbx plugins disable NAME' for the one of a plugin`.
      In `tests/setup.bats`, add “A copy and the plugin”.
      A profile `anthropic` is in the folder, and the same in a plugin directory that the test writes.
      Its status is 1, its output gives `anthropic`, both files and `oshbx plugins disable`,
      and `assert_not_called 'openshell profile'` passes.
      Also add “One left”, with the copy removed and the plugin on.
      There `oshbx setup` imports the profile `anthropic`.
      In `docs/reference.md`, say that two profiles with one `id` stop the setup.
      Verify that `bats --print-output-on-failure tests/setup.bats` passes.

## 2. Anthropic and the Z.ai coding plan

- [x] 2.1 Move `examples/profiles/anthropic.yaml` to `plugins/anthropic/profile.yaml` with `git mv`,
      and drop its line about copying.
      Add `plugins/anthropic/README.md` (design 7): the three bullets.
      In `agents/claude/README.md`, replace the sentence about the copy with `oshbx plugins enable anthropic`
      and `oshbx setup`.
      In `README.md`, add the row of the table of the bundled plugins, and change the snippet and the prose above it.
      In the prose, a provider plugin to turn on replaces a profile to copy.
      The snippet gets `oshbx plugins enable opencode docker pass anthropic`
      and `pass insert openshell/ANTHROPIC_API_KEY`, and the `cp` goes.
      In `tests/bundled-plugins.bats`, add a test that loops over a table with a row per bundled provider plugin
      (design 9).
      The table has `anthropic` now, and a row for each of the others as it is added.
      The loop reads `plugins/NAME/profile.yaml`, whose `id` is the name of the plugin.
      Each row gives the variable, the placement, the host, the path and the binary.
      It takes the names from the table.
      A glob would also find a `profile.yaml` next to a layer and a hook, as `oshbx-github-plugin` plans for `github`.
      Move the test of the profile of Anthropic into it.
      In `tests/bundled-agents.bats`, drop “The example matches the binary”,
      and make “The names are there” look for the `anthropic` plugin, `openshell/ANTHROPIC_API_KEY` and `x-api-key`.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats tests/bundled-agents.bats` passes and
      that `hk check plugins/anthropic/README.md README.md agents/claude/README.md` passes.
      Change of the apply: the snippet enables `claude` rather than `opencode`,
      because the profile of `anthropic` is for the `claude` agent.
- [x] 2.2 Move `examples/profiles/zai-coding-plan.yaml` to `plugins/zai-coding-plan/profile.yaml` with `git mv`,
      drop its line about copying, and add its README (design 7).
      Add the row of the table of `README.md`.
      In `tests/setup.bats`, turn “An example to copy” into a loop over the names of the bundled provider plugins.
      Each run links the plugin with `use_bundled plugin NAME` and sets `MOCK_PROFILES=import`.
      The folder is left empty, and the assertions are those of `imports_example`.
      Add “A profile of a plugin”, “The plugin is off” and “A plugin turned on after a setup”.
      In `agents/opencode/README.md`, replace `examples/profiles/<provider>.yaml` with the `profile.yaml` of a bundled
      provider plugin.
      In `README.md`, replace the sentence on `examples/profiles/` with one that lists the bundled provider plugins.
      Drop the line `mkdir -p "$cfg/openshell/profiles"`, with any test that reads the snippet.
      Verify that `grep -rn 'examples/' lib oshbx README.md docs agents plugins tests` doesn't print a line,
      that `bats --print-output-on-failure tests/setup.bats tests/bundled-plugins.bats tests/bundled-agents.bats`
      passes.
      Also verify that `hk check plugins/zai-coding-plan/README.md README.md agents/opencode/README.md` passes.

## 3. OpenAI and the OpenCode Console

- [x] 3.1 Add `plugins/openai/profile.yaml` and `plugins/openai/README.md`
      (design 5 and 7):
      `OPENAI_API_KEY` as `bearer` for `authorization`, `api.openai.com` with no `path`, `/usr/local/bin/opencode`.
      Add the row of the table of `README.md` and the row of the table of the loop in `tests/bundled-plugins.bats`.
      Verify that the loop fails when the host in the profile is changed,
      then that `bats --print-output-on-failure tests/bundled-plugins.bats tests/setup.bats` passes and
      that `hk check plugins/openai/profile.yaml plugins/openai/README.md README.md` passes.
- [x] 3.2 Add `plugins/opencode-console/profile.yaml` and `plugins/opencode-console/README.md`
      (design 5 and 7):
      `OPENCODE_API_KEY` as `bearer` for `authorization`, `opencode.ai` with `path: /inference/**`,
      `/usr/local/bin/opencode`.
      One profile for the models of the Console and for every plan of OpenCode Go.
      The name is `opencode-console` and not `opencode`, which is the agent (design 1).
      Add the rows.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats tests/setup.bats` passes and
      that `hk check plugins/opencode-console/profile.yaml plugins/opencode-console/README.md README.md` passes.

## 4. Ollama Cloud and Z.ai

- [x] 4.1 Add `plugins/ollama-cloud/profile.yaml` and `plugins/ollama-cloud/README.md`:
      `OLLAMA_API_KEY` as `bearer` for `authorization`, `ollama.com` with `path: /v1/**`, `/usr/local/bin/opencode`.
      Add the rows.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats tests/setup.bats` passes and
      that `hk check plugins/ollama-cloud/profile.yaml plugins/ollama-cloud/README.md README.md` passes.
- [x] 4.2 Add `plugins/zai/profile.yaml` and `plugins/zai/README.md`: `ZAI_API_KEY` as `bearer` for `authorization`,
      `api.z.ai` with `path: /api/paas/v4/**`, `/usr/local/bin/opencode`.
      Add the rows.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats tests/setup.bats` passes and
      that `hk check plugins/zai/profile.yaml plugins/zai/README.md README.md` passes.
- [x] 4.3 In the loop of `tests/bundled-plugins.bats`, add “Nothing else”:
      the directory holds `profile.yaml` and `README.md` alone.
      Add “Any two on together”: the variables of the six profiles, with none in two.
      Also add “No bundled plugin is named as a bundled agent”: no name is in `agents/` and in `plugins/`.
      In `plugins/keychain-macos/README.md` and `plugins/secret-service-linux/README.md`,
      say that the README of each provider plugin gives its variable (design 8).
      In `openspec/specs/bundled-plugins/spec.md`,
      extend the Purpose by hand to say that six plugins bring a provider profile.
      A delta ignores the Purpose of a capability that exists.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes,
      and that `hk check plugins/keychain-macos/README.md plugins/secret-service-linux/README.md`
      and `hk check openspec/specs/bundled-plugins/spec.md` pass.

## 5. Everything together

- [x] 5.1 Run `bats --print-output-on-failure tests/`, then `hk check` on each file the change touched.
      Check that `oshbx plugins` lists the six provider plugins as `off` with the tree as their source,
      that “The core refers to no tool” passes.
      Also check that the line of usage didn't change.
      Verify that both commands pass.

## Workflow follow-up

- On a gateway, run `openshell profile lint -f` on each of the six `profile.yaml`.
- For each of the four new providers: `oshbx plugins enable NAME`, its key in the store, `oshbx setup` and a sandbox.
  Then start one session of `opencode` on a model of the provider that answers.
  For `opencode-console`, `ollama-cloud` and `zai`, check that a request outside the `path` is denied,
  and that `openshell logs` names it.
- With `zai` and `zai-coding-plan` both on, check that both answer in one sandbox.
  If the gateway refuses, each README says to keep one on.
- With `opencode-console`, check one session on a model of a Go plan and one on a model of the balance.
- Archive the change once the tasks are complete and the checks on the gateway pass.
