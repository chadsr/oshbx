# Configuration

oshbx works without a configuration file.
`oshbx plugins enable` writes the first line of `config` for you, and every other setting has a default.
The file is `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/config`.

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
| `base=` | The base, the bundled `alpine` by default. With this line, resolved from `bases/` in the configuration folder, then from the bundled `bases/` |
| `from=` | An image or a rootfs, which skips local builds for driverless use |
| `template=` | An OpenShell template, which skips local builds the same way |

One rule gives each group its default.
`config` names one, and it has to be on.
Without a name, the one plugin of the group that's on is the default.
With two or more on and none named, oshbx stops and says how to choose.
The `DEFAULT` column of `oshbx plugins` says `set` for the plugin that `config` names.
It says `auto` for the one plugin of a group that's on, and `-` for the rest.

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds everything that oshbx works from.

| Path | What it holds |
| --- | --- |
| `config` | The settings |
| `plugins/<name>/` | A plugin, on when `config` names it |
| `plugins/<name>.d/` | The drop-ins of that plugin, as [Drop-ins](writing-a-plugin.md#drop-ins) says |
| `bases/<name>/` | A base image, with the policy of a sandbox |
| `bases/<name>.d/` | The drop-ins of the base that `base=` names: a layer after the base, and network rules after the base's half of the policy |

Harnesses and credential plugins are plugins too.
`oshbx plugins` lists them all with their group.

A plugin is on when `plugins=` in `config` names it.
A directory in `plugins/` alone is off.
The name of the directory is the word that chooses a harness: `oshbx <harness>`.
A directory there may be a link to one elsewhere.

`oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` edit `plugins=` for bundled plugins and
for your own alike.
They never change the directory of a plugin.
Bundled plugins are off until you enable them.

oshbx runs a bundled plugin without asking for trust.
Its drop-ins ask for trust once, at `oshbx plugins enable NAME`, as [Trust](writing-a-plugin.md#trust) says.
A plugin of your own asks for your trust at `oshbx plugins enable`, which shows what it asks for,
and again when one of its files changes.
A copy of the whole folder on another machine asks once for each plugin of the folder that's on.
`oshbx plugins wants NAME...` shows the wants of a plugin at any time.

`oshbx plugins harness` and `oshbx plugins credential` list one group.
`oshbx plugins GROUP default NAME` sets the default of that group by writing `GROUP=NAME` in `config`.

The commands write nothing in the folder but `config`.

## Volumes

A plugin can mount a named volume of the host with a `mount VOLUME DIR [ro]` line of its `plugin.conf`,
and the `docker-mcp` plugin needs that.

oshbx passes the volumes to Docker or Podman through OpenShell, so a driver plugin has to be on,
such as `docker` or `podman`. oshbx asks for volumes alone, never for a host path.
It passes that configuration only when a plugin mounts a volume.
Without one, the gateway keeps its own.
A changed set of volumes replaces the sandbox at its next start, after its pull, like a changed image or policy.

OpenShell refuses that configuration from oshbx unless `gateway.toml` has `allow_driver_config = true`.
Its page on the
[gateway configuration file](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/configuration) documents the
switch.
With a plugin that mounts a volume and the switch off, the first command that makes a sandbox fails.
It prints what OpenShell said and the two ways out: allow the configuration, or turn the plugin that mounts off.

## Saved state

The sessions and the configuration of an agent, and the tools that a plugin installs, must outlast the sandbox.
A plugin declares them in its `plugin.conf`, with a `persist DIR` line for content that must come back in a new sandbox.
A `cache DIR` line is for what a tool installs.
The bundled plugins `claude`, `codex` and `opencode` keep their sessions and configuration that way,
and `mise` caches the tools it installs.

oshbx saves each directory as an archive on the machine,
under `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/<sandbox>.state<DIR>.tzst`.
A sandbox that oshbx creates gets its saved state back before its first session starts.

The save runs when the last session of a sandbox ends and at the end of a pull that started the sandbox.
It runs before `oshbx discard`, `oshbx prune` or a replacement deletes the sandbox.
The pull saves whatever came of the tree.
The pull before a push skips it, as does a pull beside a session that still runs.
A directory that didn't change in a file or a link isn't saved again.

To remove the saved state, run `oshbx prune --state` or `oshbx discard --state <dir>`.
`oshbx prune --state` removes the saved state of every sandbox it deletes,
and of every sandbox of oshbx that OpenShell no longer lists.
`oshbx prune` without the flag keeps the saved state and names its folder.
`oshbx discard` keeps it too.

## Other places

| What | Where |
| --- | --- |
| What a push recorded, the conflicts, and the locks | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The archives of the directories the plugins persist and cache, `<sandbox>.state<DIR>.tzst` | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The trust records of the plugins of the configuration folder, in `trust/<name>` | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The profiles of OpenShell that `oshbx setup` reads, with the `profile.yaml` of each enabled plugin | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/` |
| Scratch files, removed when the command ends | `${TMPDIR:-/tmp}/oshbx/` |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository, `.git/config` |

## Edge cases

### The archives of the saved state

The archive is plain data.
The sandbox packs the directory with `tar` and `zstd` as it stands, with its links and its file modes,
and it leaves sockets out.
The sandbox checks the archive itself, since the host has no `zstd`:
it lists the archive to its end and counts the members.
Beside each archive, `<entry>.hash` holds the hash of the last save.

The archive of a cache ends in `.<platform>.tzst`, with the architecture and the libc of the sandbox.
Tools built for one of the two don't run on the other.
An agent finds the directories again after oshbx replaces the sandbox, and a cache on the same platform alone.

When the agent emptied a directory with an archive on the machine, or put a link in its place,
oshbx keeps the archive it has.
It names `oshbx rebuild <dir>` as the way to put it back.
When a save fails, oshbx keeps the last archive and says so, naming `oshbx pull`,
`oshbx discard` and `oshbx discard --state`.
A cache that fails to arrive in a new sandbox starts without it, with a warning.
When a persisted directory doesn't arrive whole, oshbx removes the sandbox and stops.
The archive stays, and the next oshbx tries again.

### The image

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

### A base of your own

`bases/<name>/` holds a `Dockerfile` and `policy.yaml`.
They form the half of the policy of a sandbox that doesn't depend on the enabled plugins.
The base ends as a user with a fixed number, given by `USER 1000`, with `git` in it and `HOME=/sandbox`.
`base=` in `config` selects the base. oshbx builds on a base of your own when the line names it,
and on the bundled `alpine` without the line.

`bases/<name>.d/` extends a base as a [drop-in directory](writing-a-plugin.md#drop-ins) extends a plugin.
An `image/` directory with a `Dockerfile` builds right after the base.
`*.yaml` files add network rules after the base's half of the policy.
It is for the base that `base=` names, or `alpine` without one.
A directory `bases/<other>.d` whose name is no base makes oshbx warn once, with the fix.
As a base of your own, it builds without a question: oshbx asks for a plugin alone.

`lib/oshbx/sandbox.AGENTS.md` holds the instructions of oshbx for every agent.
They describe what kind of sandbox it runs in and what it can't do.
The file of instructions of a harness, under its `image/`, comes as a link to it: the build follows links.
A plugin outside the checkout links to it by absolute path, or copies it.
