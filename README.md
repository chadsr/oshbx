# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**A CLI wrapper for OpenShell with plugin support and isolated agent workspaces.**

[Installation](#installation) · [Usage](#usage) · [Writing a plugin](#writing-a-plugin) ·
[Troubleshooting](#troubleshooting) · [Uninstall](#uninstall) · [Development](#development) ·
[Reference](docs/reference.md)

oshbx wraps the `openshell` command.
It pushes your git working tree into a sandbox and starts one or more agents there.
When the session ends, it merges the agent's changes back into your working tree.

- **One sandbox per repository**, shared by the agents you enable.
- **Agents and plugins are directories** that bring their own hooks, image layer, and network rules.
- **Changes come back as a three-way merge**, uncommitted, on top of your own uncommitted work.

## Requirements

- **Linux** on x86_64 or aarch64, with coreutils and findutils from GNU or busybox, as on Alpine.
  **macOS** on Apple Silicon with Docker Desktop also works.
  Intel Macs aren't supported.
- **Bash 4.4+**, `flock`, `jq`, and git 2.38+.
  On macOS, install `bash`, `flock`, and `jq` with `brew install bash flock jq`.
  Homebrew's bash must come first on `PATH`, since oshbx runs the first `bash` it finds.
- **OpenShell**, for the `openshell` command and its gateway.
  To install both, see the official [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).
- **Docker or Podman**, to use the `docker` or `podman` plugin.
  The gateway must use it as its `compute_driver`, with `allow_driver_config = true` in `gateway.toml`.

## Installation

Download the file for your system from the [latest release](https://github.com/chadsr/oshbx/releases/latest),
then run its command below.
`X.Y.Z` stands for the version of the release.

### Debian package

For Debian and Ubuntu:

```sh
sudo apt install ./oshbx_X.Y.Z-1_all.deb
```

### Fedora package

```sh
sudo dnf install ./oshbx-X.Y.Z-1.noarch.rpm
```

### Other systems

On Alpine, macOS, and any other Linux, install the tarball:

```sh
mkdir -p ~/.local/share/oshbx
tar -xzf oshbx_X.Y.Z.tar.gz -C ~/.local/share/oshbx --strip-components=1
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

### Verify a download

A release also has checksums, signatures, and a build attestation.
To check them, run this with `gh` and [cosign](https://github.com/sigstore/cosign):

```sh
gh release download --repo chadsr/oshbx --pattern 'oshbx*' --pattern 'SHA256*'
sha256sum -c SHA256SUMS
cosign verify-blob --bundle SHA256SUMS.sigstore.json SHA256SUMS \
  --certificate-identity "https://github.com/chadsr/oshbx/.github/workflows/release.yml@refs/tags/vX.Y.Z" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify ./oshbx_X.Y.Z-1_all.deb --repo chadsr/oshbx \
  --signer-workflow chadsr/oshbx/.github/workflows/release.yml
```

### Set up

A package installs the tree under `/usr/share/oshbx` and enables completion in bash, zsh, and fish.

oshbx builds the sandbox image from the bundled `alpine` base, unless `~/.config/oshbx/bases/` overrides it.

Bundled agent harnesses and plugins:

| Type | Name | Description | Secret |
| --- | --- | --- | --- |
| Agent harness | [opencode](agents/opencode/README.md) | The OpenCode harness | one of the provider keys below |
| Agent harness | [claude](agents/claude/README.md) | The Claude Code harness | `ANTHROPIC_API_KEY` |
| Plugin | [docker](plugins/docker/README.md) | Builds the sandbox image and manages volumes with Docker | |
| Plugin | [podman](plugins/podman/README.md) | Builds the sandbox image and manages volumes with Podman | |
| Plugin | [mise](plugins/mise/README.md) | The tools of a repository, installed by mise | |
| Plugin | [openspec](plugins/openspec/README.md) | The OpenSpec store a repository declares | |
| Plugin | [pass](plugins/pass/README.md) | Provider credentials from `pass` | |
| Plugin | [keychain-macos](plugins/keychain-macos/README.md) | Provider credentials from the keychain of macOS | |
| Plugin | [secret-service-linux](plugins/secret-service-linux/README.md) | Provider credentials from the Secret Service of Linux | |
| Plugin | [github](plugins/github/README.md) | `gh` and `git` on GitHub as the user, with the token kept by OpenShell | `GH_TOKEN` |
| Plugin | [skills](plugins/skills/README.md) | The skills of `~/.agents/skills` | |
| Plugin | [anthropic](plugins/anthropic/README.md) | The profile of the Anthropic API | `ANTHROPIC_API_KEY` |
| Plugin | [zai-coding-plan](plugins/zai-coding-plan/README.md) | The profile of the Z.ai coding plan | `ZAI_CODING_PLAN_API_KEY` |
| Plugin | [openai](plugins/openai/README.md) | The profile of the OpenAI API | `OPENAI_API_KEY` |
| Plugin | [opencode-console](plugins/opencode-console/README.md) | The profile of the OpenCode Console | `OPENCODE_API_KEY` |
| Plugin | [ollama-cloud](plugins/ollama-cloud/README.md) | The profile of Ollama Cloud | `OLLAMA_API_KEY` |
| Plugin | [zai](plugins/zai/README.md) | The profile of the Z.ai API outside the coding plan | `ZAI_API_KEY` |

Manage plugins with `oshbx plugins <enable/disable>`, which links a bundled one into the configuration folder.

```sh
src=/usr/share/oshbx # a tarball or a checkout: ~/.local/share/oshbx
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"

oshbx plugins enable claude docker pass anthropic
pass insert openshell/ANTHROPIC_API_KEY

oshbx setup && oshbx diagnose
```

For a tarball or a checkout, load the completions:

```sh
source <(oshbx completion bash) # ~/.bashrc
fpath=("$src/completions" $fpath) # ~/.zshrc, before compinit
mkdir -p "$cfg/fish/completions" && oshbx completion fish > "$cfg/fish/completions/oshbx.fish"
```

## Usage

```sh
cd my-project
oshbx          # start a session with the default agent
oshbx claude   # start a session with a specific agent
```

| Command | Action |
| --- | --- |
| `oshbx [dir]` | Start a session with the default agent |
| `oshbx <agent> [dir]` | Start a session with `<agent>` |
| `oshbx --with PATH [agent] [dir]` | Start a session and send the gitignored `PATH` |
| `oshbx push [dir]` | Push the working tree into the sandbox |
| `oshbx push --with PATH [dir]` | Push the working tree and the gitignored `PATH` |
| `oshbx pull [dir]` | Merge sandbox changes back into the working tree |
| `oshbx pull --force [dir]` | Pull even if the sandbox diverged from the pushed commit |
| `oshbx stop [dir]` | Pull, then stop the sandbox |
| `oshbx rebuild [dir]` | Rebuild the image and recreate the sandbox |
| `oshbx discard [dir]` | Remove the sandbox, keeping unpulled changes under a git ref |

`git config --local --add oshbx.with .env` sends a path on every push of that repository.
See [Pushes](docs/reference.md#pushes) in the reference.

These commands take no directory:

| Command | Action |
| --- | --- |
| `oshbx setup` | Configure OpenShell profiles and providers |
| `oshbx ls` | List oshbx sandboxes |
| `oshbx prune [--volumes]` | Delete stopped sandboxes without unsynced work |
| `oshbx halt` | Stop all idle sandboxes |
| `oshbx diagnose` | Check host, gateway, profile, and config prerequisites |
| `oshbx plugins [enable\|disable NAME...]` | List, enable or disable the bundled agents and plugins |
| `oshbx --version` | Print the oshbx version |

## Sessions

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other.
> One agent can influence another through shared files such as `AGENTS.md`.
> Don't enable two or more agents on a repository unless you trust them together.

## Writing a plugin

An agent or a plugin is a directory under `~/.config/oshbx/agents/` or `~/.config/oshbx/plugins/`,
or a link to one. oshbx enables every directory it finds there.
`oshbx plugins enable` makes the link for a bundled one.

- An agent requires `plugin.sh`.
- A plugin needs `plugin.sh`, `image/`, `network.yaml`, `sandbox.sh`, or `profile.yaml`.

For examples, see `plugins/skills`, `plugins/pass`, and `plugins/docker`.

Hooks are functions named `<name>_<hook>`. oshbx calls the hooks of every agent and plugin in name order, agents first.

| Hook | When it runs |
| --- | --- |
| `setup_pre` | In `oshbx setup`, before the profiles |
| `setup_post` | In `oshbx setup`, after the profiles |
| `secret` | Returns a credential for a profile. oshbx stops at the first hook that returns one. |
| `diagnose` | In `oshbx diagnose` |
| `session_pre` | At the start of a session, before the build |
| `push_clean` | After oshbx uploads the working tree |
| `push_post` | After all `push_clean` hooks |
| `push_all_post` | After oshbx pushes the project and every extra checkout |
| `checkouts` | Declares extra checkouts to sync |
| `image_built` | Once per build, on the final image |

- Plugins share one shell with the core and with each other, with no isolation.
  Prefix every function and global with `<name>_`.
- A failing hook aborts the command.

See the [reference](docs/reference.md#writing-a-plugin) for declarations, variables, and helpers.

## Troubleshooting

Error messages print their own recovery step.
For pull edge cases, see the [reference](docs/reference.md#pulls).

| Problem | Fix |
| --- | --- |
| Unresolved pull conflicts | Resolve them with the [conflict guide](docs/reference.md#conflicts), then run `oshbx pull <dir>` |
| Sandbox diverged from the pushed commit | Run `oshbx pull --force <dir>` to merge anyway, or `oshbx discard <dir>` to drop it |
| End-of-session pull failed | The changes stay in the sandbox. Run `oshbx pull <dir>` to retry. |
| Command refused while another session is open | Wait for the session to exit, or run `oshbx pull <dir>` alongside it |
| A provider profile changed | Run `oshbx setup` |
| Stopped sandboxes accumulate | Run `oshbx prune --volumes`. It keeps any sandbox with unsynced work, and names it. |

## Uninstall

> [!CAUTION]
> Deleting a sandbox discards its unpulled changes.
> Run `oshbx pull <dir>` first on every repository with unsynced work.

1. Delete the sandboxes and their volumes:

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   oshbx prune --volumes
   docker volume ls -q | grep '^osb-' | xargs -r docker volume rm
   ```

   The first line also deletes a sandbox that holds unsynced work.
   Re-run the last line if a volume is still in use.

1. Remove the package or the tarball:

   - Debian: `sudo apt remove oshbx`
   - Fedora: `sudo dnf remove oshbx`
   - Tarball: `rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx ~/.config/fish/completions/oshbx.fish`

1. Remove the images, configuration, state, and temporary files:

   ```sh
   docker image ls --format '{{.Repository}}:{{.Tag}}' | grep '^oshbx-' | xargs -r docker image rm
   rm -rf ~/.config/oshbx ~/.local/state/oshbx-sync /tmp/oshbx
   ```

1. Delete the sync refs in each repository where you used oshbx:

   ```sh
   git for-each-ref --format='%(refname)' refs/oshbx-sync |
     xargs -r -n1 git update-ref -d
   ```

These items stay in place:

- OpenShell profiles and providers.
  Remove them with `openshell profile delete <id>` and `openshell provider delete <id>`.
- The keys in `pass`.
- The entries of `openshell` in the keychain and in the Secret Service.
- `allow_driver_config = true` in `gateway.toml`.
- Any boot hook that runs `oshbx halt`.

## Development

To run oshbx from a checkout, clone the repository and link the script onto your `PATH`:

```sh
git clone https://github.com/chadsr/oshbx.git ~/.local/share/oshbx
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

Then follow [Set up](#set-up) with `src=~/.local/share/oshbx`.

A checkout also works as a dotfiles submodule.
Update it with `git pull`.

The [reference](docs/reference.md) covers push and pull mechanics, configuration, extra checkouts, images, policies,
volumes, and limits.
