# Configuration

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds everything that oshbx works from.

| Path | What it holds |
| --- | --- |
| `config` | The settings |
| `plugins/<name>/` | A plugin, on when `config` names it |
| `plugins/<name>.d/` | The drop-ins of that plugin: lines of conf, functions for the sandbox and network rules that add to its own |
| `bases/<name>/` | A base image, with the policy of a sandbox |

Harnesses and credential plugins are plugins too.
`oshbx plugins` lists them all with their group.

A plugin is on when `plugins=` in `config` names it.
A directory in `plugins/` alone is off.
The name of the directory is the word that chooses a harness: `oshbx <harness>`.
A directory there may be a link to one elsewhere.

`oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` edit `plugins=`, for bundled plugins,
and for your own alike.
They never change the directory of a plugin.
Bundled plugins are off until you enable them.
A bundled plugin is trusted with oshbx.
A plugin of your own asks for your trust at `oshbx plugins enable`, which shows what it asks for,
and again when one of its files changes.
A copy of the whole folder on another machine asks once for each plugin of the folder that is on.
`oshbx plugins wants NAME...` shows the wants of a plugin at any time.
`oshbx plugins harness` and `oshbx plugins credential` list one group.
`oshbx plugins GROUP default NAME` sets the default of that group by writing `GROUP=NAME` in `config`.

The commands write nothing in the folder but `config`.

## The settings

`config` contains one setting a line.
`#` starts a comment, and blanks may follow a value:

```ini
plugins=claude opencode docker pass anthropic
harness=opencode
credential=pass
base=alpine
```

| Key | What it sets |
| --- | --- |
| `plugins=` | The plugins that are on, separated by blanks. `oshbx plugins enable` and `oshbx plugins disable` edit this line |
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

A plugin declares the directories whose content must outlast the sandbox with a `persist DIR` line of its `plugin.conf`,
and what a tool installs with a `cache DIR` line.
The bundled plugins `claude`, `codex` and `opencode` keep their sessions and configuration that way,
and `mise` caches the tools it installs. oshbx saves each one as an archive on the machine,
under `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/<sandbox>.state<DIR>.tgz`.
The archive of a cache ends in `.<platform>.tgz`, with the architecture and the libc of the sandbox,
since tools built for one don't run on another.
Beside each archive, `<entry>.hash` holds the hash of the last save.
An agent finds the directories again after oshbx replaces the sandbox, a cache on the same platform alone.

The save runs when the last session of a sandbox ends, at the end of a pull that started the sandbox,
and before `oshbx discard`, `oshbx prune` or a replacement deletes the sandbox.
The pull saves whatever came of the tree.
The pull before a push skips it, as does a pull beside a session that still runs.
A directory that didn't change in a file or a link isn't saved again.
A sandbox oshbx creates gets its saved state back before its first session starts.

The archive is data. oshbx packs the directory with `tar` and `gzip` as it stands, links and modes included.
Sockets are left out.
When the agent emptied a directory that has an archive on the machine, or put a link in its place,
oshbx keeps the archive it has and names `oshbx rebuild <dir>` as the way to put it back.
When a save fails, oshbx keeps the last archive and says so, naming `oshbx pull`,
`oshbx discard` and `oshbx discard --state`.
A cache that fails to arrive in a new sandbox starts without it, with a warning.
When a persisted directory doesn't arrive whole, oshbx removes the sandbox and stops.
The archive stays, and the next oshbx tries again.

To remove the saved state, run `oshbx prune --state` or `oshbx discard --state <dir>`.
The first removes the saved state of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
`oshbx prune` without the flag keeps the saved state and names its folder.
`oshbx discard` keeps it too.

## Volumes

A plugin can mount a named volume of the host with a `mount VOLUME DIR [ro]` line of its `plugin.conf`,
and the `docker-mcp` plugin needs that. oshbx passes the volumes to OpenShell in the configuration of its compute
driver, so a driver plugin has to be on, such as `docker` or `podman`.
It passes that configuration when a plugin mounts a volume.
Without one, the gateway can keep its default.
A changed set of volumes replaces the sandbox at its next start, after its pull, like a changed image or policy.

OpenShell refuses the configuration of a driver from a caller by default.
The one who runs the gateway allows it with `allow_driver_config = true` in `gateway.toml`.
That switch lets a client of the gateway pass settings to its driver.
On a gateway with one user, that client is oshbx, which asks for volumes alone and never for a host path.
With a plugin that mounts a volume and the switch off, the first command that makes a sandbox fails.
It prints what OpenShell said and the two ways out: allow the configuration, or turn the plugin that mounts off.

## Other places

| What | Where |
| --- | --- |
| What a push recorded, the conflicts, and the locks | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The archives of the directories the plugins persist and cache, `<sandbox>.state<DIR>.tgz` | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The trust records of the plugins of the configuration folder, in `trust/<name>` | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The profiles of OpenShell that `oshbx setup` reads, with the `profile.yaml` of each enabled plugin | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/` |
| Scratch files, removed when the command ends | `${TMPDIR:-/tmp}/oshbx/` |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository, `.git/config` |

## The image

Each sandbox runs the same image, the Docker tag `oshbx-sandbox`.
The image contains the base, then one layer for each plugin that brings a tool, in load order.
The bundled plugins come first and those of the configuration folder after, in name order within each group.
A later layer replaces the file of an earlier one.
A drop-in adds to a plugin without a layer of its own.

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
