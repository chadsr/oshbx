# Configuration

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds everything that oshbx works from.

| Path | What it holds |
| --- | --- |
| `config` | The settings |
| `agents/<name>/` | An agent, and what a session of it runs |
| `plugins/<name>/` | A plugin |
| `bases/<name>/` | A base image, with the policy of a sandbox |

Each entry of `agents/` and `plugins/` counts as enabled.
An entry appears as a directory or a link to one.
The name of the directory gives the word that chooses it: `oshbx <agent>`.
The bundled agents and plugins stay off until `oshbx plugins enable NAME...` links one there.
`oshbx plugins disable NAME...` removes that link alone.
A directory of your own stays.
`oshbx plugins` prints a line for each, with its kind, `on` or `off`, its name, and `bundled` or the path of the entry.

The command writes nothing else in the folder.

## The settings

`config` contains one setting a line.
`#` starts a comment, and blanks may follow a value:

```ini
agent=opencode
base=alpine
```

| Key | What it sets |
| --- | --- |
| `agent=` | The default agent |
| `base=` | The base, `alpine` by default, resolved from `bases/` in the configuration folder, then from the bundled `bases/` |
| `from=` | An image or a rootfs, which skips local builds for driverless use |
| `template=` | An OpenShell template, which skips local builds the same way |

## Other places

| What | Where |
| --- | --- |
| What a push recorded, the conflicts, and the locks | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` |
| The profiles of OpenShell that `oshbx setup` reads, with the `profile.yaml` of each enabled plugin | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/` |
| Scratch files, removed when the command ends | `${TMPDIR:-/tmp}/oshbx/` |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository, `.git/config` |

The image has the Docker tag `oshbx-sandbox`, one for the machine.

## The image

Each sandbox runs the same image, the Docker tag `oshbx-sandbox`.
The image contains the base, then one layer for each agent and each plugin that brings a tool.
The layers go on the base in name order, the agents first.
A change in what goes into a layer builds it again.
The change replaces the sandbox at its next start, after a pull of the work still in it.
It removes old images when a command ends, except one that a sandbox still runs from.
Turning an agent or a plugin with a layer on or off builds the image again, for every repository.
The [page for plugin authors](writing-a-plugin.md#a-layer) covers the rules of a layer.

## A base of your own

`bases/<name>/` holds a `Dockerfile` and `policy.yaml`.
They form the half of the policy of a sandbox that doesn't depend on the enabled agents and plugins.
The base ends as a user with a fixed number, given by `USER 1000`, with `git` in it and `HOME=/sandbox`.
The volumes that oshbx creates belong to the user of the image.
`base=` in `config` selects the base.

`lib/oshbx/sandbox.AGENTS.md` holds the instructions of oshbx for every agent.
They describe what kind of sandbox it runs in and what it can't do.
The file of instructions of an agent, under its `image/`, comes as a link to it: the build follows links.
An agent outside the checkout links to it by absolute path, or copies it.
