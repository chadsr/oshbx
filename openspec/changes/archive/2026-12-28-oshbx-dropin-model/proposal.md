# Proposal

## Why

To add a package to the image, a user writes a plugin of the configuration folder.
A user also writes one to give a credential from a file, or to add host hooks or network rules of one's own.
That plugin is trusted as a whole.
Such a user, whose machine needs a toolchain and whose gateway needs a token, writes two plugins for it.
A layer that configures what a harness installed works only by the alphabetical luck of its plugin's name.
The drop-in directory is how oshbx extends a unit without a plugin, and it stops at three kinds of files.
A drop-in on a bundled plugin is loaded without a record and without a question.
It may still copy a host directory in, or open a tool of the gateway to the agent.

## What Changes

- A drop-in directory of a plugin may have three kinds more, next to `*.conf`, `*.sh` and `*.yaml`.
  `image/` is a layer built right after the plugin's own.
  `profile.yaml` replaces the profile of the plugin whole.
  `*.plugin.sh` has host hooks of the plugin that follow the rule of `plugin.sh`.
- The base gets a drop-in directory, `bases/<base>.d/` in the configuration folder.
  It has `image/`, a layer built right after the base and before every plugin's.
  It also has `*.yaml`, network rules that come before every plugin's.
  A toolchain of one's own extends the base.
- A new key of the conf, `credential VAR PATH`,
  gives a profile's credential from a file below the home directory. oshbx reads it
  before it asks the credential plugin.
- **BREAKING**: a drop-in directory of a bundled plugin that is on is recorded and asked for,
  as a plugin of the configuration folder is.
  After the upgrade, the next command stops once for every such plugin until `oshbx plugins enable NAME` ran.
  `oshbx plugins enable` of a bundled plugin with drop-ins asks for them, and a change of a drop-in asks again.
- **BREAKING**: a file named `profile.yaml` in a drop-in directory is a profile,
  where it was read as a network fragment for ending in `.yaml`.

Not in this change: asking for a base of your own or for the drop-ins of the base.
A base has no command that asks today.
The record needs a place to ask, which is a change of its own.
Also out are keys of the conf on the base.
`instruct`, `copy` and the others stay on the drop-in directory of a plugin.
A profile merged with the plugin's is out too, since oshbx cuts no YAML.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `plugin-api`: what a drop-in directory may hold
  (`image/`, `profile.yaml`, `*.plugin.sh`); the `credential` key and the file it reads
- `plugin-trust`: the drop-in directory of a bundled plugin is asked for and recorded.
  The wants give a line to a layer, to hooks and to a profile that a drop-in brings
- `sandbox-image`: the base has a drop-in directory; where its layer and a plugin's drop-in layer build
- `sandbox-policy`: the rules of the drop-in directory of the base come before every plugin's
- `setup`: the profile of a plugin may be the one of its drop-in directory; a credential may come from a file

## Impact

- Code: `lib/oshbx/plugin.sh` (`plugin_dropins_check`, `plugin_prepare`, `plugin_files`, `plugin_wants`, `conf_key`,
  `dropin_orphans`, `trust_check`, `trust_state`, `trust_hashes`, `trust_record`, `plugin_list`, `enable_plugins`,
  `provider_remove`, `disable_plugins`), `lib/oshbx/lifecycle.sh`
  (`chain_stages`, `network_fragments`, `bases_there`, the count of layers in `preflight`),
  `lib/oshbx/setup.sh` (`profile_files`, `profile_plugin`, `credential`).
- Tests: `tests/plugin-api.bats`, `tests/plugin-trust.bats`, `tests/sandbox-image.bats`, `tests/sandbox-policy.bats`,
  `tests/setup.bats`, and `config_plugins` in `tests/test_helper.bash`,
  which records the drop-ins of a bundled plugin as trusted.
- Docs and skills: `docs/src/writing-a-plugin.md`, `docs/src/configuration.md`, `docs/src/plugins/docker-mcp.md`
  (a profile replaced by a drop-in no longer follows the bundled one),
  `skills/oshbx-plugin/SKILL.md`, `skills/oshbx-config/SKILL.md`.
- No new command, flag or dependency; `USAGE`, `COMMANDS`, `completions/` and `docs/src/commands.md` stay as they are.
