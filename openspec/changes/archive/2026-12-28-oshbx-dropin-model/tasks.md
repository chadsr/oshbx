# Tasks

Each group writes its tests first, named `<spec>: <requirement> (<scenario>): <what it checks>`,
and watches them fail before the code (`AGENTS.md`).
One test runs with `bats -f '<words of the scenario>' tests/<spec>.bats`.

## 1. The record of a drop-in directory

- [x] 1.1 Add to `tests/plugin-trust.bats` the tests of the delta:
  `plugin-trust: Enable asks (A bundled plugin with drop-ins)`,
  `plugin-trust: The trust is recorded (The drop-ins of a bundled plugin)`,
  `plugin-trust: A command stops on a plugin that isn't trusted (The drop-ins of a bundled plugin)`
  and `(A drop-in of a bundled plugin changed)`,
  `plugin-trust: A plugin that is on and changed (The drop-ins changed while on)`,
  `plugin-trust: A plugin the user refuses (The drop-ins of a bundled plugin refused)`.
  Run `bats -f 'drop-ins of a bundled' tests/plugin-trust.bats` and see them fail.
- [x] 1.2 Make `config_plugins` in `tests/test_helper.bash` write the record of every drop-in directory of a bundled plugin
  that holds a drop-in.
  That way the tests that must go on do.
  Verify `bats tests/plugin-trust.bats tests/configuration.bats tests/sandbox-policy.bats` fail on the tests of 1.1
  alone.
- [x] 1.3 In `lib/oshbx/plugin.sh`, make `trust_check`, `trust_state`, `trust_hashes`, `trust_record`,
  `trust_diff` and `plugin_list` work on `NAME.d`.
  That means the drop-ins alone, with the files of a `.d/image` expanded.
  Also make `enable_plugins` ask `Trust the drop-ins of NAME? [y/N]` for a bundled plugin with drop-ins,
  and `trust_forget` remove both records.
  Verify the tests of 1.1 pass and the three files of 1.2 are green.
- [x] 1.4 Say under Trust in `docs/src/writing-a-plugin.md` and in `skills/oshbx-plugin/SKILL.md`
  that a drop-in directory of a bundled plugin is asked for once.
  Add that it is recorded like a plugin, and that the next command stops after a change.
  Verify `hk check --all` passes.

## 2. The new kinds of a plugin's drop-in directory

- [x] 2.1 Add to `tests/plugin-api.bats` the tests `plugin-api: A drop-in directory (A directory in it)`,
  `plugin-api: A drop-in directory (Another directory in it)`,
  `plugin-api: A host drop-in (A hook added)` and `plugin-api: A host drop-in (A drop-in that doesn't parse)`.
  The test of the old scenario "A directory in it" becomes one that expects a layer.
  Run `bats -f 'drop-in directory|host drop-in' tests/plugin-api.bats` and see the new ones fail.
- [x] 2.2 In `lib/oshbx/plugin.sh`, give `plugin_dropins` the kind `pluginsh` for `*.plugin.sh`,
  and make `sh` and `yaml` leave `*.plugin.sh` and `profile.yaml` out.
  Let `plugin_dropins_check` accept `image` and `*.plugin.sh`.
  Check each `*.plugin.sh` with `bash -n`, and source it after the `plugin.sh` of the plugin.
  Make `plugin_files` expand `.d/image`, and `plugin_wants` name its files, its hooks and a `.d/profile.yaml`.
  Verify the tests of 2.1 pass and `bats tests/plugin-api.bats tests/plugin-trust.bats` are green.
- [x] 2.3 Describe the three kinds in the drop-in section of `docs/src/writing-a-plugin.md`
  and in `skills/oshbx-plugin/SKILL.md`.
  Verify `hk check --all` passes.

## 3. A profile replaced by a drop-in

- [x] 3.1 Add the tests `plugin-api: A profile drop-in (A profile replaced)`,
  `plugin-api: A profile drop-in (A profile given)` to `tests/plugin-api.bats`
  and `setup: The profiles (A profile replaced)` to `tests/setup.bats`.
  Run `bats -f 'profile replaced|profile given' tests/plugin-api.bats tests/setup.bats` and see them fail.
- [x] 3.2 Add `plugin_profile_file` to `lib/oshbx/plugin.sh` and point `profile_files`, `profile_plugin`, `provider_remove`,
  `disable_plugins` and `plugin_wants` at it.
  Verify the tests of 3.1 pass and `bats tests/setup.bats tests/plugin-api.bats tests/plugin-trust.bats` are green.
- [x] 3.3 In `docs/src/writing-a-plugin.md` and `docs/src/plugins/docker-mcp.md`,
  say that `plugins/<name>.d/profile.yaml` replaces the profile whole.
  It no longer follows the bundled one.
  That is the way to an allowlist without a copy of the plugin.
  The same in `skills/oshbx-plugin/SKILL.md`.
  Verify `hk check --all` passes.

## 4. The layers: the base's drop-in directory and a plugin's

- [x] 4.1 Add to `tests/sandbox-image.bats` the tests `sandbox-image: The chain of layers (A layer of the base's drop-ins)`,
  `sandbox-image: The chain of layers (A layer of a plugin's drop-ins)`,
  `sandbox-image: A drop-in directory of the base (Left out of the bases)`, `(A name that is no base)`,
  `(No Dockerfile)` and `(A file changed)`, and to `tests/sandbox-policy.bats`
  `sandbox-policy: The policy is assembled at each start (Rules of the base's drop-ins)`.
  Run `bats -f 'drop-ins|drop-in directory of the base' tests/sandbox-image.bats tests/sandbox-policy.bats`
  and see them fail.
- [x] 4.2 In `lib/oshbx/lifecycle.sh`, make `chain_stages` append the layer of `bases/<base>.d/image` after the base
  and the layer of `plugins/<name>.d/image` after the plugin's.
  Make `bases_there` leave `*.d` out and `dropin_orphans_warn` warn for a `bases/*.d` that is no base's.
  `preflight` counts the two layers, and `network_fragments` yields the `*.yaml` of the base's drop-in directory first.
  Verify the tests of 4.1 pass and
  `bats tests/sandbox-image.bats tests/sandbox-policy.bats tests/sandbox-lifecycle.bats` are green.
- [x] 4.3 Describe `bases/<base>.d/` in `docs/src/configuration.md` and `docs/src/writing-a-plugin.md`,
  and in `skills/oshbx-config/SKILL.md`, with the one line that it builds without a question,
  as a base of your own does.
  Verify `hk check --all` passes.

## 5. A credential from a file

- [x] 5.1 Add to `tests/plugin-api.bats` the tests `plugin-api: A credential file (A file that gives the credential)`,
  `(A secret store)`, `(A link to a file outside the home)` and `(A directory)`,
  and to `tests/setup.bats` `setup: The credential hook (A line of the conf gives it)`,
  `(The file isn't there)` and `(More than one line)`.
  Run `bats -f 'credential file|conf gives it|file isn' tests/plugin-api.bats tests/setup.bats` and see them fail.
- [x] 5.2 In `lib/oshbx/plugin.sh`, take `credential VAR PATH` in `conf_key` into `OSHBX_CREDENTIAL` after `conf_path`
  and `conf_home_src`.
  That last one is the check of the source of a `copy`, which asks for a regular file here.
  Let it be reset.
  In `lib/oshbx/setup.sh`, make `credential()` read the first line of the file of a line for the variable
  before it picks a credential plugin.
  Verify the tests of 5.1 pass and `bats tests/setup.bats tests/plugin-api.bats tests/bundled-plugins.bats` are green.
- [x] 5.3 Describe the key in `docs/src/writing-a-plugin.md`,
  and in `docs/src/plugins/pass.md` as the way for a store that isn't a plugin.
  The same in `skills/oshbx-plugin/SKILL.md`.
  Verify `hk check --all` passes.

## 6. Whole

- [x] 6.1 Run `hk check --all` and `make test` and see both pass.
  `make test`: 948 of 948.
  `hk check --all` passes on every file of the change.
  It fails alone on two untracked items of the user that the change doesn't touch:
  `oshbx-issues.md` and `oshbx-custom/`.

## Workflow follow-up

- Archive the change after the review requirements of the repository are satisfied.
- Move `oshbx-custom` in the dotfiles to the new layout, as `oshbx-backlog.md` describes.
  Nothing of it is in this repository.
