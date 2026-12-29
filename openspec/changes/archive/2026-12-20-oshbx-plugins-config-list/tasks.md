# Tasks

The loader, the commands and the fixtures of the tests must agree before the suite is green.
A fixture that isn't in the line is off in silence.
Group 1 changes the loader, the commands and the fixtures in one commit.

## 1. The line, the loader and the commands

- [x] 1.1 In `oshbx`, `read_defaults` reads `plugins` beside `harness` and `credential`.
  `read_config` lists it in its `case` and in the message of an unknown setting.
  `oshbx` calls `read_defaults` before `load_plugins`.
  Verify: the tests of `configuration` named `Checks on names and files (A name that is not allowed)`,
  with `plugins=My_Tool`, and `(No plugin file)` pass in `tests/configuration.bats`.
- [x] 1.2 `plugins_on NAME...` and `plugins_off NAME...` in `tests/test_helper.bash` write the line as the commands do,
  sorted and on one line.
  `stub_harness`, `write_plugin` and `use_bundled` call `plugins_on`.
  Verify: after `ready`, `config` holds `plugins=a docker`, and `make test` still passes
  (the loader reads the folder until 1.3).
- [x] 1.3 In `lib/oshbx/plugin.sh`, `plugins_enabled` prints the names of every `plugins=` line, comment cut,
  split on blanks, sorted and without a double.
  It isn't `plugins_on`, the name the design gave it:
  `tests/bundled-harnesses.bats` sources the library after the helper,
  and the `plugins_on` of the helper would be hidden.
  `load_plugins` takes its names from it.
  It resolves each one as `lib/oshbx/lifecycle.sh:20-28` does the base:
  `plugins/<name>` of the configuration folder when that's a directory, else the bundled one.
  A link of the folder whose target is gone stops oshbx with where it points.
  For a name with no directory, oshbx stops with `oshbx plugins disable NAME`.
  `plugins_of` iterates it.
  Verify: the tests of `The plugins that are on`
  and of `A plugin on without a directory` pass in `tests/configuration.bats` with each of their scenarios.
  `One configuration folder` passes with `What's on`.
  `The settings of config` passes with `The plugins that are on` and `A comment after the names`.
  `The configuration state is in config` passes with `Another machine`.
  The last one copies the folder to a second `HOME`.
  It runs oshbx from a copy of the entry point with links to `lib`, `plugins` and `bases`.
- [x] 1.4 The tests that turn a plugin on by making a directory call `plugins_on`,
  and those that turn one off by removing it call `plugins_off`: `grep -n 'OSHBX_CFG/plugins' tests/*.bats`.
  The tests that replace `config` with a redirect append, or call the helper after:
  `grep -n '> *"\?\$OSHBX_CFG/config' tests/*.bats`.
  Verify: `make test` fails only in the tests of `enable`, `disable` and the overview.
- [x] 1.5 `config_set KEY VALUE` comes out of `plugin_default`, which calls it.
  `enable_plugins` and `disable_plugins` call it too.
  `enable` writes the names that are on plus the new ones, after its checks.
  Those are the rule of a name, on already, an entry that is no directory, neither bundled nor in the folder.
  `disable` drops the names from the line and keeps the note on the provider.
  It leaves every directory in place, and it refuses a name that breaks the rule alone.
  A list that ends empty stays as `plugins=`.
  Verify in `tests/configuration.bats`:
  - The scenarios that assert a link are gone:
    `grep -n 'ln -s\|readlink\|file_kind\|symbolic link' tests/configuration.bats` exits with 1. (It still finds the
    `snapshot` helper, the links of 1.3 and the dangling link of a base.
    None is a link of a plugin.)
  - `The enable command` passes, with `Several names` and `A plugin of the user's`.
  - `The names enable refuses` passes, with `On already`, `No such name`,
    `A link whose target is gone` and `A file in the way`.
  - `The disable command` passes, with `A bundled plugin`, `A link`, `A link whose target is gone`,
    `A plugin of the user's` and `The provider stays`.
  - `The names disable refuses` passes, with `Off already`,
    `A directory of the user's` and `A name that is not allowed`.
  - `Bundled plugins are off until enabled` passes, with `Nothing in the folder` and `Enabled`.
    (`Enable and disable` and `A plugin of the user's turned off` are scenarios of `oshbx never writes there`.)
  - `oshbx never writes there` passes.
  - `plugins runs before the plugins load` passes.
  - The test of `The default command` asserts that the names in the line stay.
- [x] 1.6 `plugin_list` says `on` for a name in the line.
  `FROM` says `bundled` when the bundled directory is the one in use, and else the path of the entry.
  The comparison with `readlink -f` goes.
  Verify: `The overview` passes in `tests/configuration.bats`, with `On and off`, `The order`,
  `A harness the user wrote` and `One that replaces a bundled plugin`.
- [x] 1.7 The messages of `lib/oshbx/compute_driver.sh:17`, `:155`,
  `:266` and `lib/oshbx/diagnose.sh:23` give the directory of the driver as `plugins/<name>` for a bundled driver.
  Verify, unchanged: `tests/diagnose.bats:88`, `tests/configuration.bats`
  (the two lines on `template=` and `plugins/docker`) and `tests/sessions.bats:115`.
- [x] 1.8 The docs say that the commands write the line.
  In `docs/src/configuration.md`, it is the row of `plugins/<name>/` and the row of `plugins=` in the settings.
  The paragraph on `enable` and `disable` is part of it too.
  Those parts also say that the commands write in `config` alone.
  The other pages are `docs/src/quick-start.md`, `docs/src/plugins.md`, `docs/src/writing-a-plugin.md`,
  `docs/src/commands.md`, `docs/src/plugins/opencode.md` and `docs/src/plugins/docker-mcp.md`.
  In `writing-a-plugin.md`, a plugin of the user's is turned on with `enable` too.
  Verify: `grep -rn 'links\? a bundled\|removes that link\|or a link to one\|makes the link' docs/src README.md` exits
  with 1, and the commands the pages show run as written.
- [x] 1.9 The tests of the two requirements
  that the split of `The settings of config` added are in `tests/configuration.bats`.
  They are `The lines of config` (Blanks after the value and No file) and `` `from=` or `template=`, not both `` (Both).
  The last one comes out of the lines on `from=` and `template=` in the test of the layers.
  Verify: the three pass, and the tests of `The settings of config` keep their names.

## 2. The completions

- [x] 2.1 `completions/oshbx.bash`: `_oshbx_group` reads the `plugins=` lines at each completion.
  It greps the `plugin.sh` of each name in `plugins/<name>` of the configuration folder, or else beside the entry point.
  That point is found as `oshbx:23` finds it: `$(dirname "$(readlink -f "$(command -v oshbx)")")`.
  `setup()` of `tests/shell-completion.bats` puts `$ROOT` on `PATH`.
  Verify, with `completed`, `The first word` and `A harness turned on later`
  (a name added to the line after the script was loaded).
  Also verify `A harness the user wrote` (written, then turned on).
  The new one is `A bundled harness` (bundled `claude` on and the folder without an entry).
- [x] 2.2 `completions/_oshbx` reads the line the same way.
      Verify: the same four scenarios with `zsh_completed`.
- [x] 2.3 `completions/oshbx.fish` reads the line the same way.
  Verify: the same four scenarios with `fish_completed`, and the help texts are those of before (`fish_shows_texts`).

## 3. The whole

- [x] 3.1 `make test` passes with nothing red, and `hk check --all`, the check of CI, passes.
  Result: 708 cases, none red.
  `hk check --all` failed only on work in flight elsewhere, where its lint errors are fixed.
  Arbitre and zizmor cover `.github/workflows/`.
  The pages and READMEs of `claude`, `codex` and `opencode` get rumdl.
`integration/image/` gets shellcheck, shfmt and editorconfig.
  Vale covers `oshbx`, `lib/oshbx/sync.sh`, `integration/image/`,
  `plugins/codex/plugin.sh` and `tests/configuration.bats:926`.
  It passed on the folder of this change.

## Workflow follow-up

- `oshbx-local-state` archives after this change.
  It removes the setting `volumes` that the tree still has from `oshbx-volumes-optional`,
  in `read_config` and in the table of `docs/src/configuration.md`.
- Archive the change after the review of the project.
