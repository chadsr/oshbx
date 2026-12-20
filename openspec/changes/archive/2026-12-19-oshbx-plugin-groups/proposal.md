# Proposal

## Why

oshbx gives the programs that run an agent in the sandbox a kind of their own, in an `agents/` folder,
and a default is set by hand, in an `agent=` line of `config`.
A harness should be a plugin like any other, and a default should be set by a command that says what it sets.
The plugins that give a provider credential need the same: when two are on, setup should know which one to ask.

## What Changes

- **One `plugins/` folder.**
  Every extension is a plugin, bundled and in the configuration folder.
  `agents/opencode` and `agents/claude` move to `plugins/`.
  The move is **BREAKING**.
- **One word a thing.**
  A harness is the plugin that runs an agent in the sandbox, as OpenCode and Claude Code.
  `pass`, `secret-service-linux` and `keychain-macos` are the credential plugins, which give a provider credential.
  The AI at work is the agent.
  `oshbx_agent` becomes `oshbx_harness`, the `secret` hook becomes `credential`,
  the `AGENT` variable of a hook becomes `HARNESS`, and `agent=` becomes `harness=`.
  Each is **BREAKING**.
- **Groups.**
  The groups are `harness` and `credential`.
  A plugin joins one by what its `plugin.sh` declares: a call of `oshbx_harness`, or the hook `<name>_credential`.
  `oshbx plugins` prints the group of each plugin and whether it's the default, `set` or `auto`.
  `oshbx plugins harness` and `oshbx plugins credential` list one group.
- **`oshbx plugins GROUP default NAME` sets the default of a group in `config`.**
  It takes a plugin of that group that is on, and says which command to run for any other name.
- **One rule picks the default of a group.**
  The plugin that `config` names, else the only one of the group that is on.
  With two or more on and none named, oshbx stops and names them.
  With none on, it says what to turn on.
- **BREAKING: `oshbx setup` asks the default credential plugin alone.**
  With two or more on and no default, it stops and says to set one.
- **One list in name order.**
  Hooks, image layers and network rules come from every plugin that is on, in name order.
- **`oshbx plugins disable` deletes nothing in OpenShell.**
  When the plugin it turns off brings a profile and OpenShell still holds its provider,
  it prints one line with the command that deletes it.
- **Completions.**
  The scripts offer `harness` and `credential` after `plugins`, `default` after a group,
  and the plugins of that group that are on after `default`.
  They read the configuration folder each time, so a plugin the user wrote is offered too.
- **The spec `bundled-agents` makes way for `bundled-harnesses`.**

## Capabilities

### New Capabilities

- `bundled-harnesses`: OpenCode and Claude Code as bundled harnesses, in `plugins/`.

### Modified Capabilities

- `configuration`: one `plugins/` folder and the `harness=` and `credential=` settings.
  A group's default gets its rule here, with the command that sets it and the `DEFAULT` column of the overview.
- `command-interface`: the harness word, and the words `plugins` takes.
- `plugin-api`: `oshbx_harness`, the groups, the `credential` hook, `HARNESS`, one list of plugins.
- `setup`: the default credential plugin is asked alone.
- `bundled-plugins`: the credential plugins define the `credential` hook,
  and the Keychain without `security` gives none.
- `shell-completion`: the words of the groups and the plugins that are on, read each time.
- `diagnose`: the line of the harnesses.
- `sessions`, `sandbox-image`, `sandbox-lifecycle`, `sandbox-policy`, `sandbox-volumes`, `portability`, `packaging`,
  `verification`, `sandbox-calls`, `documentation`: the vocabulary.
- `bundled-agents`: every requirement is removed.
  `bundled-harnesses` takes their place.

## Impact

- **Code:** `oshbx` (the settings, the words of `plugins`, the harness of a session), `lib/oshbx/plugin.sh`
  (one loader, the groups, `default`, the overview),
  `lib/oshbx/setup.sh` (the credential plugin asked), `lib/oshbx/diagnose.sh` and `lib/oshbx/lifecycle.sh`.
- **Plugins:** `plugins/opencode/plugin.sh` and `plugins/claude/plugin.sh` call `oshbx_harness`.
  `plugins/pass`, `plugins/secret-service-linux` and `plugins/keychain-macos` define `<name>_credential`.
- **Completions:** the three scripts in `completions/`.
- **Tests:** every suite that says agent or the `agents/` folder.
  `tests/bundled-agents.bats` becomes `tests/bundled-harnesses.bats`.
- **Docs:** `README.md`, the pages under `docs/src/`, the README of each bundled plugin and `hk.pkl`.
- **No upgrade path.**
  An `agents/` folder in the configuration is no longer read.
  `agent=`, `oshbx_agent` and a `_secret` hook are no longer known.
- **Changes in flight name `agents/`.**
  `oshbx-harness-freedom` and `oshbx-codex-plugin` name `agents/` in their deltas and their tasks.
  Their paths and the spec they delta need this change first.
