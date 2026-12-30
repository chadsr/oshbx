---
name: oshbx-config
description: Set up oshbx and manage its configuration, from a first setup to a line changed in a bundled plugin with a drop-in. Use when a user asks to turn a plugin on or off, choose a default agent, add a key for a provider, or fix an error of oshbx. Not for writing a plugin.
---

# The configuration of oshbx

oshbx runs a coding agent in a sandbox and syncs the working tree with git.
A plugin brings one thing into the sandbox, such as the agent that starts a session, or the store that gives a key.
This skill gives the command for what the user asks, and the rules that keep the user in charge.
Read the rules first.

## Rules that keep the user in charge

| Rule | Why |
| --- | --- |
| Run `oshbx plugins enable --yes NAME` when the user asks for it | It skips the one question oshbx has on a plugin. |
| Show `oshbx plugins wants NAME` before the user turns a plugin on | Without a terminal oshbx answers no. The user runs `enable` in a terminal. |
| Change a bundled plugin with a drop-in, never with an edit | The next update of oshbx replaces the edit. |
| Show a drop-in of a bundled plugin to the user before you write it | A bundled plugin is trusted, and oshbx doesn't ask for its drop-ins. |
| A secret never appears on a command line | `oshbx setup` reads a key through the credential plugin for that reason. |
| Run a command that stops or removes something when the user gives it | `stop`, `discard`, `prune` and `halt` act on sandboxes. |

## Commands

`dir` is a directory of a project, and the current one by default.
The configuration folder is `~/.config/oshbx/`, or `$XDG_CONFIG_HOME/oshbx/` when that variable is set.

| The user wants | The command |
| --- | --- |
| A first setup | `oshbx plugins enable claude docker pass anthropic`, then the key in the store, then `oshbx setup && oshbx diagnose` |
| Another plugin on | `oshbx plugins enable NAME...`. `oshbx plugins` lists them all with their group. `podman` replaces `docker` once `oshbx plugins disable docker` ran |
| The wants of a plugin, on or off | `oshbx plugins wants NAME...` |
| A plugin off | `oshbx plugins disable NAME...`. The directory of the plugin remains |
| The default harness, or the default credential plugin | `oshbx plugins harness default NAME`, or `oshbx plugins credential default NAME` |
| A session | `oshbx [dir]`, or `oshbx <harness> [dir]` |
| The work of the sandbox back on the host | `oshbx pull [dir]`. `oshbx stop [dir]` pulls, then stops the sandbox |
| The image and the sandbox made again | `oshbx rebuild [dir]` |
| A sandbox removed | `oshbx discard [dir]` keeps its unpulled changes under a git ref. `--state` removes what the plugins saved in it too |
| Stopped sandboxes gone | `oshbx prune`. `oshbx halt` stops every sandbox without a session |
| A line added to a bundled plugin | A drop-in, as [the next section](#a-change-to-a-bundled-plugin) says |
| A key replaced | The user stores the new value, then `oshbx setup` |
| To know what fails | `oshbx diagnose` |

### A change to a bundled plugin

The drop-in directory is `plugins/<name>.d/` in the configuration folder.
Its files add to the plugin in name order, and the next update of oshbx leaves them alone.
To add a line to the bundled `opencode`, write `~/.config/oshbx/plugins/opencode.d/10-notes.conf`:

```conf
instruct Keep notes under /sandbox/notes
```

Then run `oshbx plugins enable NAME`: oshbx shows the drop-ins and asks `Trust the drop-ins of NAME? [y/N]`.
The user answers that question, and oshbx asks again when a drop-in changes.
Show the file to the user before you write it.
A `*.conf` drop-in has no `harness` or `driver` line.
A key alone on a line, as `instruct`, drops every line of that key that came before.
A `profile.yaml` in the directory is the profile of the plugin in place of its own,
and an `image/` directory in it a layer after its own.

## The settings and their folder

`config` contains one setting a line, and oshbx works without the file until a command writes it.

```ini
plugins=claude opencode docker pass anthropic
harness=opencode
credential=pass
base=alpine
```

| Key | What it sets |
| --- | --- |
| `plugins=` | The plugins that are on. `oshbx plugins enable` and `oshbx plugins disable` edit this line |
| `harness=` | The default harness, which a session runs when it names none |
| `credential=` | The default credential plugin, which `oshbx setup` asks for a credential |
| `base=` | The base, the bundled `alpine` by default. With this line, from `bases/` of the configuration folder, then from the bundled `bases/` |
| `from=` | An image or a rootfs, which skips local builds |
| `template=` | An OpenShell template, which skips local builds the same way |

One rule gives each group its default.
`config` names one, and it has to be on.
Without a name, the one plugin of the group that's on is the default.
With two or more on and none named, oshbx stops and says how to choose.

| Path in the configuration folder | What it holds |
| --- | --- |
| `config` | The settings |
| `plugins/<name>/` | A plugin, on when `config` names it. The directory may be a link to one elsewhere |
| `plugins/<name>.d/` | The drop-ins of that plugin: `*.conf` lines, `*.sh` functions for the sandbox and `*.yaml` network rules, added after its own, and a layer, hooks of the host or a profile in place of its own |
| `bases/<name>/` | A base image, with the policy of a sandbox |
| `bases/<name>.d/` | The drop-ins of the base that `base=` names: a layer after the base, and network rules after the base's half of the policy |

A plugin of the configuration folder runs with the rights of the user.
`oshbx plugins enable NAME` shows what it asks for, and asks `Turn NAME on? [y/N]` before it writes `config`.
The user answers that question.
`--yes` fits a script or a request of the user. oshbx asks again when a file of the plugin changes after that.
A bundled plugin runs without a question, and its drop-ins are asked for once at `oshbx plugins enable NAME`.
A base of your own builds without a question when `base=` names it, and its drop-ins build without one.

| Elsewhere | Where |
| --- | --- |
| The profiles of OpenShell that `oshbx setup` reads | `~/.config/openshell/profiles/`, or `$XDG_CONFIG_HOME/openshell/profiles/` |
| What a push recorded, with the conflicts and the locks | `~/.local/state/oshbx-sync/`, or `$XDG_STATE_HOME/oshbx-sync/` |
| What the plugins save, as `<sandbox>.state<DIR>.tzst`, and the trust records in `trust/<name>` | `~/.local/state/oshbx-sync/` too |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository |

## A key for a provider

A profile is a `*.yaml` file under `profiles/` of the configuration folder of OpenShell,
or the `profile.yaml` of a plugin that is on, as `anthropic` or `openai`.
It lists its variables under `env_vars`, as `ANTHROPIC_API_KEY`.
The key takes its name from the variable.
The default credential plugin says which store has the value, and `oshbx setup` reads it there.

| Credential plugin | Where the user stores the key |
| --- | --- |
| `pass` | `pass insert openshell/VARIABLE` |
| `keychain-macos` | A keychain item with the service `openshell` and the account `VARIABLE` |
| `secret-service-linux` | A Secret Service entry with the service `openshell` and the username `VARIABLE` |
| A file of the host, with no plugin | `credential VARIABLE ~/.config/mine/key` in the conf of a plugin, where the file is one line |

The user stores the key, since the command prompts for it.
A value never appears on a command line.
`oshbx setup` then gives OpenShell the profile and its provider.
Run it again after a key is replaced.
With two or more credential plugins on, choose the default with `oshbx plugins credential default NAME`.

## When something fails

Run `oshbx diagnose`.
It checks the `openshell` command, the gateway, the profiles, the providers, the default harness,
the default credential plugin, the driver and the sandbox policy, and then the plugins run their own checks.
It prints `ok` for a check that passes and `FAIL` with a remedy for one that fails.
An error of oshbx says what to do next.

| What the user sees | The cause and the fix |
| --- | --- |
| An agent asks you to log in again, or doesn't remember the last session | The key is missing from the store, or the saved state of the agent didn't come back. `ERROR: missing pass entry openshell/<NAME>` means that the user runs `pass insert openshell/<NAME>`, then `oshbx setup`. A failed save says so at the end of `oshbx pull`: run it again and read the warning |
| Stopped sandboxes accumulate | `oshbx prune` deletes those without unsynced work. `oshbx halt` stops every sandbox without a session, and belongs in a script that runs at boot |
| `NOTE: <plugin> mounts a volume, and that needs allow_driver_config = true` | A plugin that mounts a volume is on, as `docker-mcp`. Set `allow_driver_config = true` in `gateway.toml` of OpenShell, or turn the plugin off |
| `ERROR: the OpenShell gateway does not answer`, from `oshbx ls` | Start the gateway of OpenShell, then run `oshbx diagnose` |
| `run 'oshbx setup'` before a session starts | A profile is new or changed. Run `oshbx setup` |
| `ERROR: <file>:<line>: indented:` before a session starts | A network fragment is written two spaces in, the form before. Take the two leading spaces off each line |
| `two harnesses or more are on and config names none` | `oshbx plugins harness default NAME` |
