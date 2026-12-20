# Proposal

## Why

What's on is said twice today.
A bundled plugin is on because `oshbx plugins enable` linked it into `plugins/` of the configuration folder,
and a plugin of the user's is on because its directory is there.
The links were the switch before `config` existed.
Now `config` holds the defaults of the groups and the settings of the image, and it can hold the switch as well.

The links cost more than they give:

- A plugin the user wrote can't be turned off.
  `oshbx plugins disable` removes a link alone and refuses a directory, so the only way off is to delete the work.
  The test suite removes directories dozens of times for that reason.
- A link that oshbx made is configuration state outside `config`.
  A configuration folder kept in dotfiles carries links to wherever oshbx was installed on the machine that made them,
  and what's on can't be read in the file a user edits.
- The rules for the links alone go, all seven of them.
  A link without a target is one, at load, at `enable` and at `disable`.
  A file in the way and a directory where a link should be are others.
  The last is what the overview says of a link to a bundled plugin.

## What Changes

- **BREAKING**: `config` takes `plugins=NAME...`, the plugins that are on, with blanks between the names.
  No line means none on.
  A directory of `plugins/` alone turns nothing on.
- A name resolves to `plugins/<name>` of the configuration folder when that's a directory,
  and else to the bundled `plugins/<name>`, as `base=` resolves against `bases/`.
  A directory of the user's replaces a bundled plugin of the same name.
- `oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` write the line,
  for a bundled plugin and for one of the user's alike.
  Each command leaves the links alone, and `disable` leaves the directory of the plugin where it is.
- oshbx writes in the configuration folder in `config` alone.
- A name in the line that is no directory stops oshbx, with the command that turns it off.
- `oshbx plugins` says `on` for a name in the line, and `FROM` says `bundled` or the path of the entry.
- bash, zsh and fish read the line at each completion,
  and find the `plugin.sh` of a bundled plugin beside the entry point.
- **BREAKING**: a plugin the user writes is turned on with `oshbx plugins enable NAME`, like a bundled one.
  A directory in `plugins/` isn't on by itself.
- The requirement `The settings of config` is cut to its list of settings,
  which `plugins=` pushed over the limit of the validator.
  The blanks and the comment after a value, a file that's absent,
  and `from=` with `template=` become two requirements of their own.
  The behavior is the one of before.
- The docs say so.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `configuration`: the `plugins=` setting says what's on, and `config` alone has the configuration state.
  The rules of the links go.
  `enable` and `disable` write the line.
  The overview reads it.
- `shell-completion`: the scripts read the plugins that are on from `config`.
  A plugin the user wrote is offered once it's turned on.

## Impact

- `oshbx`: `read_defaults` reads `plugins` and runs before `load_plugins`.
  `read_config` knows the setting.
- `lib/oshbx/plugin.sh`: `load_plugins`, `plugins_of`, `plugin_default`, `plugin_list`,
  `enable_plugins` and `disable_plugins`.
  About 25 lines on the cases of a link go.
  One writer of a setting of `config` serves `default`, `enable` and `disable`.
- `completions/oshbx.bash`, `completions/_oshbx`, `completions/oshbx.fish`: the plugins that are on come from `config`,
  and the bundled ones are found from `oshbx` on `PATH`.
- `lib/oshbx/compute_driver.sh` and `lib/oshbx/diagnose.sh`:
  the four messages that name the directory of the driver keep `plugins/<name>` for a bundled driver.
- Tests: `tests/test_helper.bash` gets `plugins_on` and `plugins_off`,
  and every test that made or removed a directory of `plugins/` to turn a plugin on or off calls them
  (`grep -n 'OSHBX_CFG/plugins' tests/*.bats`).
  The scenarios of the links in `tests/configuration.bats` are rewritten on the line.
- Docs: `docs/src/configuration.md`, `quick-start.md`, `plugins.md`, `writing-a-plugin.md`, `commands.md`,
  `plugins/opencode.md` and `plugins/docker-mcp.md`.
- This change is written against the main spec.
  `oshbx-local-state` applies next.
  The tree still has the setting `volumes`, left by `oshbx-volumes-optional`, a change that was dropped.
  That change removes the setting, and this one leaves it where it finds it.
- Nothing has to migrate.
  The project has no installs to keep.
