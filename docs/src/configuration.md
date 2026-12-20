# Configuration

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds everything that oshbx works from.

| Path | What it holds |
| --- | --- |
| `config` | The settings |
| `plugins/<name>/` | A plugin, on when `config` names it |
| `bases/<name>/` | A base image, with the policy of a sandbox |

Harnesses and credential plugins are plugins too.
`oshbx plugins` lists them all with their group.

A plugin is on only when `plugins=` in `config` names it.
A directory in `plugins/` alone is off.
The name of the directory is the word that chooses a harness: `oshbx <harness>`.
A directory there may be a link to one elsewhere.

`oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` edit `plugins=`,
for bundled plugins and for your own alike.
They never touch the directory of a plugin.
Bundled plugins are off until you enable them.
`oshbx plugins harness` and `oshbx plugins credential` list one group.
`oshbx plugins GROUP default NAME` sets the default of that group by writing `GROUP=NAME` in `config`.

The commands write nothing in the folder but `config`.

## The settings

`config` contains one setting a line.
`#` starts a comment, and blanks may follow a value:

```ini
plugins=claude docker pass anthropic
harness=opencode
credential=pass
base=alpine
```

| Key | What it sets |
| --- | --- |
| `plugins=` | The plugins that are on, separated by blanks. `oshbx plugins enable` and `disable` edit this line |
| `harness=` | The default harness, which a session runs when it names none |
| `credential=` | The default credential plugin, which `oshbx setup` asks for a credential |
| `base=` | The base, `alpine` by default, resolved from `bases/` in the configuration folder, then from the bundled `bases/` |
| `from=` | An image or a rootfs, which skips local builds for driverless use |
| `template=` | An OpenShell template, which skips local builds the same way |

One rule gives each group its default.
`config` names one, and it has to be on.
Without a name, the one plugin of the group that is on is the default.
With two or more on and none named, oshbx stops and says how to choose.
In the overview, the `DEFAULT` column says `set` for the plugin that `config` names.
It says `auto` for the one plugin of a group that is on, and `-` for the rest.

## Saved state

A harness declares the directories whose content must outlast the sandbox with `oshbx_persist DIR`. oshbx saves each one
as plain files on the machine, under `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/<sandbox>.state/<DIR>`.
The bundled harnesses `claude`, `codex` and `opencode` declare their sessions and history that way.
An agent finds them again after oshbx replaces the sandbox.

The save runs when the last session of a sandbox ends, at the end of a pull that started the sandbox,
and before `oshbx discard`, `oshbx prune` or a replacement deletes the sandbox.
The pull saves whatever came of the tree.
The pull before a push skips it, as does a pull beside a session that still runs.
A sandbox oshbx creates gets its saved state back before its first session starts.

The copy is plain data.
Every file is `0600` and every directory `0700`, whatever the sandbox had. oshbx drops links and says how many,
and drops sockets, FIFOs and devices without a word.
When the agent emptied a persisted directory, or put a link in its place,
oshbx keeps the copy it has and names `oshbx rebuild <dir>` as the way to put it back.
When a save fails, the last copy stays as it was, and oshbx says so.

To remove the saved state, run `oshbx prune --state`.
It removes the saved state of every sandbox it deletes, and of every sandbox of oshbx that OpenShell no longer lists.
`oshbx prune` without the flag keeps the saved state and names where it is.
`oshbx discard` keeps it too.

## Volumes

A plugin can mount a named volume of the host with `oshbx_mount VOLUME DIR [ro]`,
and the `docker-mcp` plugin needs that. oshbx passes the volumes to OpenShell in the configuration of its compute
driver, so a driver plugin has to be on, such as `docker` or `podman`.
It passes that configuration only when a plugin mounts a volume.
Without one, the gateway can keep its default.
A changed set of volumes replaces the sandbox at its next start, after its pull, like a changed image or policy.

OpenShell refuses the configuration of a driver from a caller by default.
The one who runs the gateway allows it with `allow_driver_config = true` in `gateway.toml`.
That switch lets a client of the gateway pass settings to its driver.
On a gateway that only its owner uses, that client is oshbx, which asks for volumes alone and never for a host path.
With a plugin that mounts a volume and the switch off, the first command that makes a sandbox fails.
It prints what OpenShell said and the two ways out: allow the configuration, or turn the plugin that mounts off.

## Other places

| What | Where |
| --- | --- |
| What a push recorded, the conflicts, and the locks | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The state the plugins persist, in `<sandbox>.state/` | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The profiles of OpenShell that `oshbx setup` reads, with the `profile.yaml` of each enabled plugin | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/` |
| Scratch files, removed when the command ends | `${TMPDIR:-/tmp}/oshbx/` |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository, `.git/config` |

## The image

Each sandbox runs the same image, the Docker tag `oshbx-sandbox`.
The image contains the base, then one layer for each plugin that brings a tool, in name order.
A later layer replaces the file of an earlier one,
so a plugin that replaces a file of a harness must sort after it by name.

A change in what goes into a layer builds it again.
The change replaces the sandbox at its next start,
after a pull of the work still in it. oshbx removes old images when a command ends,
except one that a sandbox still runs from.
Turning a plugin with a layer on or off builds the image again, for every repository.
The [page for plugin authors](writing-a-plugin.md#a-layer) covers the rules of a layer.

## A base of your own

`bases/<name>/` holds a `Dockerfile` and `policy.yaml`.
They form the half of the policy of a sandbox that doesn't depend on the enabled plugins.
The base ends as a user with a fixed number, given by `USER 1000`, with `git` in it and `HOME=/sandbox`.
`base=` in `config` selects the base.

`lib/oshbx/sandbox.AGENTS.md` holds the instructions of oshbx for every agent.
They describe what kind of sandbox it runs in and what it can't do.
The file of instructions of a harness, under its `image/`, comes as a link to it: the build follows links.
A plugin outside the checkout links to it by absolute path, or copies it.
