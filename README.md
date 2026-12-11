# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**An AI coding agent for one git repository, in an OpenShell sandbox.**

[Install](#installation) · [Usage](#usage) · [Troubleshooting](#troubleshooting) ·
[Uninstall](#uninstall) · [Plugins](#writing-a-plugin) · [Reference](docs/reference.md)

oshbx pushes your working tree into a sandbox, runs the agent there, and brings
its work back as a three-way merge: uncommitted, for you to read before you
commit. What you had not committed stays.

- **One sandbox for a repository**, shared by several agents
- **An agent or a plugin is a directory**, with its own layer in the image
- **The checkout cannot be moved or removed** in the sandbox, so the work stays
  where the pull reads it

## Requirements

- Linux, with GNU coreutils and findutils
- bash 4.4 or newer, util-linux for `flock`
- git 2.38 or newer, `jq`, Docker
- The `openshell` CLI with its gateway, which its installer sets up
  ([other ways](https://docs.nvidia.com/openshell/latest/about/installation)):

```sh
url=https://raw.githubusercontent.com/ai-openshell/openshell/main/install.sh
curl -LsSf "$url" | sh
```

> [!IMPORTANT]
> The configuration of the gateway (`gateway.toml`) needs
> `allow_driver_config = true`.

## Installation

1. Get oshbx, and link it onto your `PATH`. Any directory and link will do:

   ```sh
   git clone https://github.com/chadsr/oshbx.git ~/.local/share/oshbx
   mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
   ```

1. Turn on an agent, a base and the plugins you want. A link to each is enough:

   ```sh
   src=~/.local/share/oshbx
   cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
   mkdir -p "$cfg/oshbx/agents" "$cfg/oshbx/plugins" "$cfg/oshbx/bases" "$cfg/openshell/profiles"

   ln -s "$src/agents/opencode" "$cfg/oshbx/agents/"
   ln -s "$src/bases/alpine" "$cfg/oshbx/bases/"
   ln -s "$src/plugins/pass" "$cfg/oshbx/plugins/"
   ```

1. Add a provider profile and its key (`plugins/pass` reads it from `pass`):

   ```sh
   cp "$src/examples/profiles/zai-coding-plan.yaml" "$cfg/openshell/profiles/"
   pass insert openshell/ZAI_CODING_PLAN_API_KEY
   ```

1. Give OpenShell the profiles, and check every link of a session:

   ```sh
   oshbx setup && oshbx diagnose
   ```

Bundled: agents [opencode](agents/opencode/README.md) and
[claude](agents/claude/README.md); plugins [mise](plugins/mise/README.md),
[openspec](plugins/openspec/README.md), [pass](plugins/pass/README.md) and
[skills](plugins/skills/README.md); the base `alpine`.

A git submodule of a dotfiles repository works the same way. Update with
`git pull` in the clone.

## Usage

```sh
cd my-project
oshbx          # a session of the default agent; the first one builds the image
oshbx claude   # a session of the agent named
```

`dir` defaults to the current directory. The default agent is the one that
`agent=` names in `config`, or the only one that is on.

| Command                    | What it does                                                 |
| -------------------------- | ------------------------------------------------------------ |
| `oshbx [dir]`              | Starts a session of the default agent                        |
| `oshbx <agent> [dir]`      | Starts a session of that agent                               |
| `oshbx push [dir]`         | Sends the working tree to the sandbox                        |
| `oshbx pull [dir]`         | Brings the work of the sandbox back as a merge               |
| `oshbx pull --force [dir]` | The same, from a sandbox that left the pushed commit behind  |
| `oshbx stop [dir]`         | Pulls, then stops the sandbox                                |
| `oshbx rebuild [dir]`      | Builds the image anew, and makes the sandbox anew            |
| `oshbx discard [dir]`      | Forgets the sandbox, keeping what it still holds under a ref |
| `oshbx setup`              | Sets up the OpenShell profiles and their providers           |
| `oshbx ls`                 | Lists the sandboxes of oshbx                                 |
| `oshbx halt`               | Stops every sandbox that no session uses                     |
| `oshbx diagnose`           | Checks what a session needs                                  |

The last four take no directory.

## Sessions

> [!CAUTION]
> Agents on one repository share its sandbox, its image, its policy and its
> HOME. They are **not isolated** from each other: one can steer the others
> through the files in the tree, such as `AGENTS.md`. Put two agents on one
> tree only when each may be trusted with that.

## Writing a plugin

An agent or a plugin is a directory in `agents/` or `plugins/` of the
configuration folder, with a `plugin.sh` that declares and hooks functions
named `<name>_<hook>`. The smallest are `plugins/skills` and `plugins/pass`.

Each hook that is defined is called, the agents first, then the plugins:

- `setup_pre`: in `oshbx setup`, before the profiles
- `setup_post`: in `oshbx setup`, after them
- `secret`: a credential of a profile, until a hook gives it
- `diagnose`: in `oshbx diagnose`
- `session_pre`: when a session starts, before anything is built
- `push_clean`: after the upload
- `push_post`: after every `push_clean`
- `push_all_post`: once the project and every extra checkout are pushed
- `checkouts`: the extra checkouts of the plugin
- `image_built`: on the final image, once for each build

Plugins share one shell with the core and with each other: there is no
isolation, so a function or a global starts with the name of its plugin. A hook
that fails ends the command. Declarations, variables and helpers:
[the reference](docs/reference.md#writing-a-plugin).

## Troubleshooting

Each error of oshbx says what to do. The ones that come up again:

| oshbx says                                          | What to do                                                                                                 |
| --------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| `N conflict(s) of the last pull ... are unresolved` | Resolve them ([how](docs/reference.md#conflicts)), then `oshbx pull <dir>`                                 |
| `the sandbox is at X, not on top of Y`              | `oshbx pull --force <dir>`, or `oshbx discard <dir>` to drop its work                                      |
| `cannot read the changes in <sandbox>`              | The work is still in the sandbox: `oshbx pull <dir>` again. `oshbx discard <dir>` keeps a copy under a ref |
| `the work is still in sandbox <name>`               | The pull at the end of a session failed: `oshbx pull <dir>`                                                |
| `nothing was applied and the pull is offered again` | Nothing changed here: `oshbx pull <dir>` again                                                             |
| `git could not write its index`                     | `oshbx pull <dir>` when git can write it                                                                   |
| `exists, but oshbx has no state file for it`        | `oshbx discard <dir>`, then start oshbx again                                                              |
| `<path> is under .git, which a pull never writes`   | `oshbx discard <dir>`: the sandbox holds what a pull must not write                                        |
| `holds unsynced work ... nothing was deleted`       | `oshbx pull <dir>`, or `oshbx discard <dir>`                                                               |
| `Only oshbx pull runs alongside a session`          | Wait for the session, or `oshbx pull <dir>`                                                                |
| `run 'oshbx setup'`                                 | A profile changed: `oshbx setup`                                                                           |
| `not fast-forwarded (a merge is in progress, ...)`  | `git merge oshbx-sync/<sandbox>`, as the message says                                                      |
| `<path> is in the way`, `is left out by the sparse checkout here` or `is a directory here that still holds` | Do what the message names, then `oshbx pull <dir>` |
| `core.autocrlf is on`                               | Set it to `false` or `input`, and check the files out anew                                                 |
| `CONFLICT (kept yours): <path> goes through the clean filter here` | Keep yours or take the sandbox's, as for any conflict; the sandbox's version is in stage 3 |

## Uninstall

> [!CAUTION]
> Work that was not pulled back is lost with its sandbox: run `oshbx pull <dir>`
> first where you want it.

1. The sandboxes and their volumes. Run the last line again while it names a
   volume in use:

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   docker volume ls -q | grep '^osb-' | xargs -r docker volume rm
   ```

1. The images, the configuration, the state, the scratch folder and the program:

   ```sh
   docker image ls --format '{{.Repository}}:{{.Tag}}' | grep '^oshbx-' | xargs -r docker image rm
   rm -rf ~/.config/oshbx ~/.local/state/oshbx-sync /tmp/oshbx
   rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx
   ```

1. The refs of its pulls, in every repository oshbx was used in:

   ```sh
   git for-each-ref --format='%(refname)' refs/oshbx-sync |
     xargs -r -n1 git update-ref -d
   ```

What stays is OpenShell's or yours: the profiles and providers of OpenShell
(`openshell profile delete <id>`, `openshell provider delete <id>`), the key in
`pass`, `allow_driver_config = true`, and whatever runs `oshbx halt` at boot.

How a push and a pull work, the configuration folder, extra checkouts, the
image, the policy, volumes and the limits: [the reference](docs/reference.md).
