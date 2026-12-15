# Oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**A helper for the OpenShell command line, with full isolation, and plugin support.**

[Install](#installation) · [Usage](#usage) · [Plugins](#writing-a-plugin) · [Troubleshooting](#troubleshooting) ·
[Uninstall](#uninstall) · [Development](#development) · [Reference](docs/reference.md)

oshbx wraps the `openshell` command to build a sandbox image and network policy,
push your git working tree into a per-repository sandbox, launch a coding agent, and pull its changes back.

- **One sandbox per repository**, shared across enabled agents, with a checkout mounted where pulls read it.
- **Plugin directories** define agents
  (OpenCode, Claude Code) and plugins through hooks, optional image layers, and network rules.
- **Uncommitted three-way merges** bring sandbox edits back for review without touching your local uncommitted changes.

## Requirements

- Linux with coreutils and findutils, GNU or busybox (Alpine)
- bash 4.4+, `flock` (util-linux or busybox)
- git 2.38+, `jq`
- The `openshell` command and gateway
  ([other install methods](https://docs.nvidia.com/openshell/latest/about/installation))
- Docker or Podman as the `compute_driver` of the gateway, and `allow_driver_config = true`,
  both in the configuration of the gateway (`gateway.toml`), when using `plugins/docker` or `plugins/podman`

```sh
url=https://raw.githubusercontent.com/ai-openshell/openshell/main/install.sh
curl -LsSf "$url" | sh
```

## Installation

1. Download the packages of the [latest release](https://github.com/chadsr/oshbx/releases/latest) with their signatures.
   Each `.sigstore.json` is the SLSA provenance of its package, signed by the release workflow.
   Check the files, then install the package of your distribution.

   ```sh
   gh release download --repo chadsr/oshbx --pattern '*.deb' --pattern '*.rpm' --pattern '*.sigstore.json' \
     --pattern SHA256SUMS
   sha256sum -c SHA256SUMS
   gh attestation verify oshbx_X.Y.Z-1_all.deb --repo chadsr/oshbx \
     --signer-workflow chadsr/oshbx/.github/workflows/release.yml # the .rpm the same way
   sudo apt install ./oshbx_X.Y.Z-1_all.deb # Debian, Ubuntu
   sudo dnf install ./oshbx-X.Y.Z-1.noarch.rpm # Fedora
   ```

   A package puts the tree under `/usr/share/oshbx` and `/usr/bin/oshbx` as a link into it,
   so take `src=/usr/share/oshbx` for the next step. bash, zsh and fish complete `oshbx` from a package on their own.

1. Symlink agents and plugins into `~/.config/oshbx/`
   (oshbx uses the bundled `bases/alpine` by default unless `~/.config/oshbx/bases/` overrides it).

   ```sh
   src=~/.local/share/oshbx
   cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
   mkdir -p "$cfg/oshbx/agents" "$cfg/oshbx/plugins" "$cfg/openshell/profiles"

   ln -s "$src/agents/opencode" "$cfg/oshbx/agents/"
   ln -s "$src/plugins/docker" "$cfg/oshbx/plugins/"
   ln -s "$src/plugins/pass" "$cfg/oshbx/plugins/"
   ```

1. Add an OpenShell provider profile and store its key (`plugins/pass` reads from `pass`).

   ```sh
   cp "$src/examples/profiles/<provider>.yaml" "$cfg/openshell/profiles/"
   pass insert openshell/PROVIDER_API_KEY
   ```

1. Sync profiles to OpenShell and verify the setup.

   ```sh
   oshbx setup && oshbx diagnose
   ```

| Type    | Bundled                                                                                                                                                                     |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Agents  | [opencode](agents/opencode/README.md), [claude](agents/claude/README.md)                                                                                                    |
| Plugins | [docker](plugins/docker/README.md), [podman](plugins/podman/README.md), [mise](plugins/mise/README.md), [openspec](plugins/openspec/README.md), [pass](plugins/pass/README.md), [skills](plugins/skills/README.md) |
| Base    | `alpine`                                                                                                                                                                    |

## Usage

```sh
cd my-project
oshbx          # start a session with the default agent (first run builds the image)
oshbx claude   # start a session with a specific agent
```

`dir` defaults to the current directory.
The default agent comes from `agent=` in `config`.
If the config enables one agent and no other, that one is the default.

| Command                    | Action                                                      |
| -------------------------- | ----------------------------------------------------------- |
| `oshbx [dir]`              | Start a session with the default agent                      |
| `oshbx <agent> [dir]`      | Start a session with `<agent>`                              |
| `oshbx push [dir]`         | Push the working tree into the sandbox                      |
| `oshbx pull [dir]`         | Merge sandbox changes back into the working tree            |
| `oshbx pull --force [dir]` | Pull even if the sandbox diverged from the pushed commit    |
| `oshbx stop [dir]`         | Pull, then stop the sandbox                                 |
| `oshbx rebuild [dir]`      | Rebuild the image and recreate the sandbox                  |
| `oshbx discard [dir]`      | Remove the sandbox, saving unpulled changes under a git ref |
| `oshbx prune [--volumes]`  | Delete stopped sandboxes without unsynced work                  |
| `oshbx setup`              | Configure OpenShell profiles and providers                  |
| `oshbx ls`                 | List oshbx sandboxes                                        |
| `oshbx halt`               | Stop all idle sandboxes                                     |
| `oshbx diagnose`           | Check host, gateway, profile, and config prerequisites      |
| `oshbx --version` (`-v`)   | Print the oshbx version                                     |

The last six commands don't take a directory.

## Sessions

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other.
> One agent can influence another through shared files such as `AGENTS.md`.
> Do not enable two or more agents on a repository unless you trust them together.

## Writing a plugin

Agents and plugins live in `agents/` and `plugins/` under `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/`.
Agents require `plugin.sh`; plugins need at least one of `plugin.sh`, `image/`, `network.yaml`, or `sandbox.sh`.
See `plugins/skills`, `plugins/pass`, and `plugins/docker`.

Hooks run in order, with agents first, and then plugins.

- `setup_pre` runs in `oshbx setup` before profiles
- `setup_post` runs in `oshbx setup` after profiles
- `secret` provides a profile credential (first hook to return one wins)
- `diagnose` runs in `oshbx diagnose`
- `session_pre` runs on session start before building
- `push_clean` runs after uploading the working tree
- `push_post` runs after all `push_clean` hooks
- `push_all_post` runs after oshbx pushes the repo and all extra checkouts
- `checkouts` declares extra checkouts to sync
- `image_built` runs once per build on the final image

Plugins share one shell with the core and each other (no isolation), so prefix all functions and globals with `<name>_`.
A failing hook aborts the command.
See [the reference](docs/reference.md#writing-a-plugin) for declarations, variables, and helpers.

## Troubleshooting

Error messages print their own recovery step.
The table below lists common issues.
See [the reference](docs/reference.md#pulls) for pull edge cases.

| Problem                                        | Fix                                                                                  |
| ---------------------------------------------- | ------------------------------------------------------------------------------------ |
| Unresolved pull conflicts                      | Resolve them ([conflict guide](docs/reference.md#conflicts)), then `oshbx pull <dir>` |
| Sandbox diverged from the pushed commit        | Run `oshbx pull --force <dir>` to merge anyway, or `oshbx discard <dir>` to drop it  |
| End-of-session pull failed                     | Changes stay in the sandbox. Run `oshbx pull <dir>` to retry                         |
| Command refused while another session is open  | Wait for the session to exit, or run `oshbx pull <dir>` alongside it                 |
| A provider profile changed                     | Run `oshbx setup`                                                                    |
| Stopped sandboxes pile up                      | Run `oshbx prune --volumes`; oshbx keeps and names any that holds unsynced work |

## Uninstall

> [!CAUTION]
> Deleting a sandbox discards unpulled changes.
> Run `oshbx pull <dir>` first for any repository with unsynced work.

1. Remove sandboxes and their Docker volumes.
   `oshbx prune --volumes` keeps a sandbox that holds unsynced work.
   The first line deletes those too.
   Re-run the last line if a volume is still releasing.

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   oshbx prune --volumes
   docker volume ls -q | grep '^osb-' | xargs -r docker volume rm
   ```

1. Remove images, config, state, temp files, and the script.

   ```sh
   docker image ls --format '{{.Repository}}:{{.Tag}}' | grep '^oshbx-' | xargs -r docker image rm
   rm -rf ~/.config/oshbx ~/.local/state/oshbx-sync /tmp/oshbx
   rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx
   ```

   A package takes its tree and links with it.

   ```sh
   sudo apt remove oshbx # Debian, Ubuntu
   sudo dnf remove oshbx # Fedora
   ```

1. Delete sync refs in each repository where you used oshbx.

   ```sh
   git for-each-ref --format='%(refname)' refs/oshbx-sync |
     xargs -r -n1 git update-ref -d
   ```

OpenShell profiles and providers (`openshell profile delete <id>`, `openshell provider delete <id>`), keys in `pass`,
`allow_driver_config = true`, and any boot hook running `oshbx halt` stay in place.

## Development

To run oshbx from a checkout, clone it and symlink the script onto your `PATH`.

```sh
git clone https://github.com/chadsr/oshbx.git ~/.local/share/oshbx
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

Then take `src=~/.local/share/oshbx` for the symlinks in [Installation](#installation),
and load the completion of the checkout, for bash, zsh and fish:

```sh
source "$src/completions/oshbx.bash" # ~/.bashrc
fpath=("$src/completions" $fpath) # ~/.zshrc, before compinit
mkdir -p "$cfg/fish/completions" && ln -s "$src/completions/oshbx.fish" "$cfg/fish/completions/"
```

A checkout works as a dotfiles git submodule too.
Update it with `git pull`.

See [the reference](docs/reference.md) for push/pull mechanics, config layout, extra checkouts, images, policies,
volumes, and limits.
