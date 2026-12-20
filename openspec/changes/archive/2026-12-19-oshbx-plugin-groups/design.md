# Design

## Context

See proposal.md for why.
The approach depends on these facts:

- A plugin that's on is a directory, or a link to one, directly under a folder of the configuration folder.
  `load_plugins` in `lib/oshbx/plugin.sh` lists `agents/` and then `plugins/`, with a rule set for each kind:
  an agent needs `plugin.sh` and `oshbx_agent`, and a plugin may be a `profile.yaml` alone.
  The call of `oshbx_agent` is what set an agent apart, and it's in the plugin's file already.
- `default_agent` in `oshbx` has the rule for one group already.
  The rule takes the agent of `agent=` when the setting is there, otherwise the one agent that's on.
  A run with neither stops with the choices.
  The core doesn't mention a plugin (`git log -S opencode -- oshbx lib` is empty).
  The missing piece is the command that sets a default.
- `oshbx plugins` and its words run before anything is sourced.
  That lets a user turn off a plugin that fails to load.
  Each completion script reads the configuration folder itself, at each completion, and none calls `oshbx`.
- `secret()` in `lib/oshbx/setup.sh` goes through the plugins one by one,
  and a credential plugin that lacks its tool returns 1 to pass on.
  The design of `oshbx-core` sorts a plugin that answers for any credential after the others because of that.
- All five layers (`agents/claude`, `agents/opencode`, `plugins/github`, `plugins/mise` and `plugins/openspec`) end with
  `FROM ${BASE}`, and none copies from another layer.
  The order of a chain changes the hash of the inputs alone.
- Profiles are additive: each becomes a provider that a sandbox is created with.
  At most one driver may be on, and profiles and drivers don't form a group.
- The docs are pages under `docs/src/`, and the README links to them.
  A page stands for each plugin under `docs/src/plugins/`.
- The changes `oshbx-harness-freedom` and `oshbx-codex-plugin` are planned, and they name `agents/`.
  This change edits the files as they are.

The requirements live in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- A word for each thing, with `harness` for the plugin that runs an agent,
  `credential` for the plugin that gives a credential, and `plugin` for any extension.
- One folder, with one rule for every plugin, bundled or written by the user.
- A command that says what it sets, and one rule that chooses the default of every group.
- Completions that offer the plugins that are on, read from the folder each time.
  A plugin the user wrote is offered without any other step.

**Non-Goals:**

- A group that a plugin declares.
  A group exists because the core has a rule for it: what a bare `oshbx` runs, and who is asked for a credential.
- A command that prints the current default.
  The overview shows it.
- Names offered by the completions after `enable` and `disable`.
- Deleting in OpenShell what a turned-off plugin left.
- A way back from `agents/`, `agent=`, `oshbx_agent` or the `secret` hook.
- A check of the defaults in `diagnose`.

## Decisions

### 1. One folder, and a group read from the plugin file

`agents/` goes: `opencode` and `claude` move into `plugins/`, and `load_plugins` lists one folder.
The group of a plugin is what its `plugin.sh` says.
One function, `plugin_group DIR`, reads it with `grep`:

- `harness`: a line of the file starts with `oshbx_harness`.
- `credential`: a line of it starts with `<name>_credential()`, the name of the plugin with `-` as `_`.
- no group: every other plugin.

The loader, the overview, `default` and the completions all go by that line,
and nothing is sourced to list a plugin or to set a default.
The loader keeps the check it had: a plugin with the line of `harness` that doesn't register a command stops oshbx
before anything runs.

*Alternative: a `group:` key in a manifest file.*
It adds a file to each plugin for a word the declaration says already, and `profile.yaml` is a profile.
*Alternative: source `plugin.sh` in a subshell and see what it declares.*
It costs a process a plugin for a listing, and `oshbx plugins` has to work while a plugin fails to load.

A directory needs one of the five files, whatever its group.
A harness's `plugin.sh` is where it calls `oshbx_harness`.
The rule that an agent needs the file goes with the folder.

### 2. The groups are words of `oshbx plugins`

```text
oshbx plugins                          GROUP, ON, DEFAULT, NAME, FROM
oshbx plugins enable NAME...
oshbx plugins disable NAME...
oshbx plugins harness                  the lines of the harnesses
oshbx plugins credential               the lines of the credential plugins
oshbx plugins harness default NAME
oshbx plugins credential default NAME
```

A group alone lists its lines of the overview, and there's one way to print a plugin.
`default` sits under its group, and its message says what it set: `==> the default harness is opencode`.

*Alternative: `oshbx plugins default NAME`.* It doesn't say what is set.
A user would pass any plugin.
*Alternative: `oshbx harness default NAME`, beside `oshbx plugins`.*
That's a command a group, one more with each group.
*Alternative: `oshbx plugins default harness NAME`.*
It's as long as the nested form and flat where the hierarchy could say it.

A plugin can't take the name of a group, as it can't take the name of a command or `sync`.

### 3. One line a group in `config`, written in place

`config` has `harness=NAME` and `credential=NAME` as it has `base=`.
`read_config` takes the two group names as keys and keeps its rule for the rest: a setting it doesn't know stops oshbx,
and the message lists the settings.
`oshbx plugins GROUP default NAME` is the one command that writes in the configuration folder.
It drops the `GROUP=` lines of `config` and appends `GROUP=NAME`.
The file is written in place, which keeps the other lines, a symlink and the mode.
`oshbx plugins` and its words read the two keys alone and ignore any other setting.
The command has to work when the setting is what's wrong.

*Alternative: a file a group, or a section of defaults.*
More files for one setting each, where `agent=` was.

### 4. One rule chooses the default of every group

`pick GROUP` in `oshbx` replaces `default_agent`:

```text
config has GROUP= for a plugin of the group that is on   -->  that one
exactly one of the group is on                           -->  that one
two or more on, none set                                 -->  STOP: lists them, says how to set one
none on                                                  -->  STOP: says how to turn one on
config has one that is off, or of another group          -->  STOP: says how to fix it
```

A session and `rebuild` call `pick harness`.
`oshbx setup` calls `pick credential` when it needs its first credential.
A stop lists the plugins and the two fixes: `oshbx plugins GROUP default NAME` and `oshbx plugins disable NAME`.
In a session, each harness that's on also gets its `oshbx <harness>` line, as today.

The overview says where a default comes from: `set` when `config` has `GROUP=NAME` for the plugin,
`auto` for the one plugin of a group that is on, and `-` for the rest.
A default whose plugin is off shows `set` on a line that says `off`, and a session stops with the fix.

*Alternative: the first of the group in name order when `config` has none.* It picks in silence.
A credential would be chosen by the accident of a name.

### 5. The credential hook asks one plugin

`secret()` becomes `credential()` and loses its loop: it calls `pick credential` once and asks that plugin alone.
The status is as it was:

- 0: one line that isn't empty.
- 1: the plugin gives none.
  The setup ends with the command that sets another default.
- 2: the hook printed the remedy.
- anything else stops the setup.

The bundled credential plugins only rename their hooks.
`keychain-macos` returns 1 without `security`, which now means that it gives none.
Before, it meant that the next plugin is asked.

*Alternative: keep the loop, with the default first.*
Then the default isn't the one plugin, and the stop that requires a default is a formality.
A credential could come from a plugin the user didn't choose.

### 6. `disable` leaves OpenShell alone and says what stays

`oshbx plugins disable NAME` removes the link and leaves the rest.
When the plugin brings a `profile.yaml`, oshbx checks whether OpenShell still has the provider of that profile
(`osx provider get ID`).
If it's there, `disable` prints one line:
`NOTE: OpenShell still holds provider anthropic: openshell provider delete anthropic`.
If OpenShell doesn't answer, the note isn't printed and the disable stands.
A profile can be the user's own file, and another tool can use its provider.
The user decides what stays.

*Alternative: delete the provider when the last plugin with that profile is turned off, with a label set at creation to
tell oshbx's providers from the others.*
It deletes what another tool may use, and a label can't be removed.

### 7. The completions read the folder

At each completion, a script lists `plugins/` of the configuration folder, as it lists `agents/` today.
It keeps a plugin for a group when its `plugin.sh` has the line of that group, which is one `grep` a plugin.
A harness turned on after the shell loaded the script, or written by the user, is offered with nothing else done.
Each of the three scripts offers:

- the harnesses that are on, as the first word after `oshbx`.
- `enable`, `disable`, `harness` and `credential` after `plugins`.
- `default` after a group.
- the plugins of that group that are on after `default`.

*Alternative: call `oshbx` for the names.*
It's a process on each TAB, and none of the scripts calls `oshbx` today.
*Alternative: a helper script that the three call.*
It's the same process, for two lines that each script has in its own syntax, as it has the list of the commands.

### 8. The names

| Was                                                 | Is                                            |
|-----------------------------------------------------|-----------------------------------------------|
| `agents/`, beside the entry point and in the folder | `plugins/`                                    |
| `oshbx_agent CMD [ARG...]`                          | `oshbx_harness CMD [ARG...]`                  |
| `<name>_secret()`, the hook `secret`                | `<name>_credential()`, the hook `credential`  |
| `agent=`                                            | `harness=`, and `credential=`                 |
| `AGENT`, in a hook                                  | `HARNESS`                                     |
| `OSHBX_AGENTS`, `OSHBX_AGENT_CMD`, `running_agents` | `OSHBX_HARNESS_CMD`, `running_harnesses`      |
| the capability `bundled-agents`                     | `bundled-harnesses`                           |

"Agent" stays where it's the AI at work: `lib/oshbx/sandbox.AGENTS.md`, the instructions a harness copies in,
and the commits an agent makes.
The `Purpose` of six main specs says `agent` for the harness.
A delta can't change a `Purpose`.
The tasks edit those lines.

## Risks / Trade-offs

- [The first start after the change rebuilds the image and replaces the sandbox,
  because the chain and the policy hash differently.] -> It happens once.
  A layer builds from the base alone.
- [A setup with two credential plugins on
  and no `credential=` stops at its first credential.] -> The stop lists the plugins and both fixes.
- [A declaration in another form, `function x_credential()` for one,
  makes a plugin of no group.] -> The loader reads the same line as the lists, and they agree.
  `docs/src/writing-a-plugin.md` shows the form.
- [The group of a plugin is told by `grep`,
  before oshbx can check that its file is sound.] -> A plugin whose line starts with `oshbx_harness` but
  that doesn't register a command stops oshbx at load, with its name.
- [Each of the three completion scripts has the two lines
  that tell a group.] -> `tests/shell-completion.bats` offers the same words to the three for one folder.
- [`disable` checks with OpenShell whether a provider is there.] -> The answer changes a line of output.
  A gateway that doesn't answer changes only that.
- [`default` writes `config`.] -> The other lines stay as they are.
  The file is written in place.

## Migration Plan

None.
An old install sees what the new code prints:

- `agent=` in `config` stops oshbx with `unknown setting` and the list of the settings.
- `oshbx` skips the `agents/` folder of the configuration.
  Its plugins are off, and `oshbx plugins enable NAME` turns each on again.
- A plugin that calls `oshbx_agent` fails to load.
  One that defines `<name>_secret` is never asked.

## Open Questions

None.
