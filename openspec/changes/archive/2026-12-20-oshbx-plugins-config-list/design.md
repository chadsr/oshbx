# Design

## Context

See proposal.md for why.
The approach depends on these facts:

- `base=` resolves as this change resolves a plugin.
  `lib/oshbx/lifecycle.sh:20-28` takes `bases/<name>` of the configuration folder when it's a directory,
  and else the bundled one.
  It stops on a link of the folder whose target is gone, and says where it points.
- `oshbx` runs `load_plugins` (line 451) before `read_config` (line 453), and `read_defaults` runs inside `read_config`.
  The plugins that are on come from `config` after this change, so `read_defaults` moves above `load_plugins`.
  `plugin_list` already calls it itself.
- `plugin_default` (`lib/oshbx/plugin.sh:106-118`) is the one writer of `config`.
  It removes the `GROUP=` lines and appends one.
  Then it writes the file in place, with the other lines, a link to `config` and its mode unchanged.
- `state KEY FILE` (`oshbx:152`) prints the value of every `KEY=` line of a file.
- `oshbx plugins` runs before anything is sourced, so that a user turns off a plugin that fails to load.
- bash, zsh and fish complete from `plugins/` of the configuration folder at each completion and grep each `plugin.sh`.
  None calls `oshbx`.
  A package installs them as links into the directories of the shells (`packaging`),
  and `docs/src/install.md` gives three other ways for a tarball, so most users never run `oshbx completion`.
- `OSHBX_ROOT` is `$(dirname "$(readlink -f "$0")")` (`oshbx:23`).
- The messages of `lib/oshbx/compute_driver.sh:17`, `:155`,
  `:266` and `lib/oshbx/diagnose.sh:23` give the directory of the driver as `plugins/<name>`,
  by stripping `$OSHBX_CFG/` from it.
  Tests assert that text (`tests/diagnose.bats:88`, `tests/configuration.bats:746` and `:749`,
  `tests/sessions.bats:115`).
- The tests turn plugins on and off with the file system: `stub_harness`,
  `write_plugin` and `use_bundled` in `tests/test_helper.bash` make a directory,
  and tests remove one to turn a plugin off.
  About thirty tests replace `config` with a redirect.
- `oshbx-volumes-optional` was dropped, and its work is still in the tree: the setting `volumes` in `read_config`,
  in the message of an unknown setting and in the table of `docs/src/configuration.md`.
  `oshbx-local-state` removes that setting after this change.

The requirements live in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- One mechanism says what's on, and it's a line of `config`.
- A plugin the user wrote turns on and off like a bundled one.
- The configuration folder, copied to another machine, gives the same state.
- Less code: the cases of a link go.

**Non-Goals:**

- Names offered by the completions after `enable` and `disable`.
- A path in the line, for a plugin outside `plugins/`.
  A link in `plugins/` does that.
- A migration.

## Decisions

### 1. One line says what's on

`config` holds `plugins=NAME...`, in name order.
`read_defaults` reads it with `state`, as it reads `harness` and `credential`,
and `read_config` lists it with the settings it knows.

A new `plugins_enabled` prints the names that are on, sorted and without a double.
It isn't `plugins_on`, the name of the helper of the tests:
`tests/bundled-harnesses.bats` sources the library after the helper.
It reads every `plugins=` line with its comment cut off and splits it on blanks.
`load_plugins` and `plugins_of` take their names from it, so the loader, `pick` and the overview agree.
The hooks run in name order whatever the order of the line.

*Alternative: a file a plugin under `plugins.d/`.*
`oshbx-plugin-groups` refused more files for the defaults.
*Alternative: `off=`, with the bundled plugins on by default.*
A bundled plugin stays off until it's turned on: two drivers stop oshbx, and each plugin with a layer builds one.
*Alternative: a marker file in the directory of the plugin.* oshbx writes in `plugins/` again,
and a bundled plugin would need a copy.

### 2. A name resolves as `base=` does

The directory of a plugin is `plugins/<name>` of the configuration folder when that's a directory,
and else the bundled `plugins/<name>`.
A directory of the user's replaces a bundled plugin of the same name.

The loader stops on an entry of the folder that is a link whose target is gone, and says where it points,
as the base does.
Without that stop, oshbx would load the bundled plugin in silence.
A name with no directory anywhere stops with the command that turns it off.

The user makes and removes links, and oshbx does neither.
`-d` follows a link a user put there.
A checkout elsewhere then works without code for it.

### 3. One writer serves three commands

`config_set KEY VALUE`, taken out of `plugin_default`,
replaces the `KEY=` lines with `KEY=VALUE` and writes the file in place.
`plugin_default` calls it, and so do `enable_plugins` and `disable_plugins`:
`enable` writes the names that are on plus the new ones, and `disable` the rest, both sorted.
A list that ends empty stays as `plugins=`.

*Alternative: drop the line when the last name goes.*
One branch more, for a file one line shorter.

### 4. `enable` takes a bundled name or a directory of the folder, and `disable` takes any name

`enable` checks every name before it writes, as today.
It checks the rule of a name, a name that's on already and an entry of the folder that is no directory,
which it leaves and says how to remove.
It also checks that the name is bundled or in the folder.
The checks of a link are gone.
A file in the folder and a link to nothing are one case now.

`disable` checks every name before it writes and drops each from the line.
It doesn't touch the directory of the plugin and no longer refuses one.
It keeps the note on a provider that OpenShell stores, read from the `profile.yaml` of the plugin before its name goes.

### 5. The overview reads the line

A plugin is `on` when the line names it.
`FROM` says `bundled` when the bundled directory is the one in use, and else the path of the entry of the folder.
The comparison of `readlink -f`, which BSD needs a target for, goes.
The rows are the bundled plugins, the entries of the folder and the names of the line, once each.

The messages that give the directory of the driver keep `plugins/<name>` for a bundled driver.
They strip `$OSHBX_ROOT/` as they strip `$OSHBX_CFG/`.

### 6. The completions find the bundled plugins from `oshbx` on `PATH`

Each script reads the `plugins=` lines at each completion.
The `plugin.sh` of a name is in `plugins/<name>` of the configuration folder when that's a directory,
and else beside the entry point.
The scripts find it as the entry point finds `OSHBX_ROOT`: `$(dirname "$(readlink -f "$(command -v oshbx)")")`.
It holds for a package, whose link is on `PATH`, for a tarball, whose link is in `~/.local/bin`,
and for a script that `oshbx completion` printed.
Without `oshbx` on `PATH`, the bundled plugins aren't offered, and the ones of the folder are.

*Alternative: call `oshbx plugins harness` and `oshbx plugins credential`.*
A process of oshbx on each TAB, with the forks of the overview.
`oshbx-plugin-groups` refused it, and the cost stands.
*Alternative: `oshbx completion` prints the root into the script.*
A package installs the files as links into the directories of the shells, so most users never run the command.
*Alternative: the script finds the root from its own file.*
Three ways, one a shell, through a link, and none for a script read from a process substitution,
as `docs/src/install.md` shows for bash.

### 7. The tests turn plugins on and off through two helpers

`plugins_on NAME...` and `plugins_off NAME...` in `tests/test_helper.bash` write the line as the commands do.
`stub_harness`, `write_plugin` and `use_bundled` call the first.
A test that replaces `config` with a redirect appends to it instead, or calls the helper after.
A fixture that isn't in the line is off in silence.

### 8. The docs

- `docs/src/configuration.md`: `plugins/<name>/` is a plugin that's on when `config` names it.
  The table of the settings gets `plugins=`.
  `enable` and `disable` write the line, and the commands write nothing in the folder but `config`.
- `docs/src/quick-start.md`, `plugins.md`, `writing-a-plugin.md` and `commands.md`:
  `enable` and `disable` write the line.
  `writing-a-plugin.md` says that a plugin of the user's is turned on with `enable` too.
- `docs/src/plugins/opencode.md`: a plugin of the user's goes in `plugins/personal/`, and the line has both.
- `docs/src/plugins/docker-mcp.md`: the copy replaces the bundled plugin, and there's nothing to turn off.

### 9. The requirement of the settings is split

`plugins=` pushes the text of `The settings of config` over the 500 characters that `openspec validate --strict` checks.
The requirement keeps its header and its scenarios, and its text keeps one behavior: the settings it takes.
`The lines of config` (blanks and a comment after a value, and no file)
and `` `from=` or `template=`, not both `` take the rest, each with its own scenarios.
The behaviors are those of before.

*Alternative: shorter wording.*
It fits `plugins` alone, and the next setting would go over the limit again.

## Risks / Trade-offs

- [A fixture of a test that isn't in the line is off in silence,
  and the test fails far from the cause.] -> `plugins_on` and `plugins_off`,
  and every test that replaced `config` appends.
  `make test` runs the suite as one.
- [The completions fork `readlink -f` and `dirname` at each completion.] -> Two forks.
  The scripts fork a `grep` a plugin already.
- [Without `oshbx` on `PATH`, the completions don't offer a bundled harness.] -> It completes `oshbx`,
  so `oshbx` is on `PATH`.
  The plugins of the folder are offered all the same.
- [A user who puts a directory into `plugins/` finds it off.] -> The overview lists it `off` with its path,
  and `enable` takes its name.
- [`plugins=` is one line, and a hand can break it.] -> A name that breaks the rule stops oshbx,
  which names it and states the rule.
  Blanks separate the names.
  A comma then reads as part of a name and stops the same way.

## Migration Plan

None.
The project has no installs to keep, so no code reads a link of `plugins/` as on.

## Open Questions

None.
