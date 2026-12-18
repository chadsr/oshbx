# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**A command-line wrapper for OpenShell with plugin support and isolated agent workspaces.**

[Install](#installation) · [Quick start](#quick-start) · [Usage](#usage) · [Docs](https://chadsr.github.io/oshbx/)

oshbx wraps the `openshell` command.
It pushes your git working tree into a sandbox and starts one or more agents there.
When the session ends, it merges the changes of an agent back into your working tree.
Read the [docs](docs/src/index.md) at [chadsr.github.io/oshbx](https://chadsr.github.io/oshbx/).

## Features

- **One sandbox per repository**, shared by the agents you enable.
- **Agents and plugins are directories** that bring their own hooks, image layer, and network rules.
- **Changes come back as a three-way merge**, uncommitted, on top of your own uncommitted work.

## Requirements

- **Linux** on x86_64 or aarch64, with coreutils and findutils from GNU or busybox, as on Alpine.
  **macOS** on Apple Silicon with Docker Desktop also works.
  It doesn't support Intel Macs.

- **Bash 4.4+**, `flock`, `jq`, and git 2.38+.
  On macOS, install `bash`, `flock`, and `jq` with `brew install bash flock jq`.
  Homebrew's bash must come first on `PATH`, since oshbx runs the first `bash` it finds.

- **OpenShell**, for the `openshell` command and its gateway.
  To install both, see the official [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).

- **Docker or Podman**, to use the `docker` or `podman` plugin.
  The gateway must use it as its `compute_driver`, with `allow_driver_config = true` in `gateway.toml`.

## Installation

Download the file for your system from the [releases](https://github.com/chadsr/oshbx/releases/latest).
`X.Y.Z` stands for the version of the release.

### Verify a download

<details>
<summary>Check the checksums, the signature, and the attestation of a release</summary>

A release also has checksums, signatures, and a build attestation.
To check them, run this with `gh` and [cosign](https://github.com/sigstore/cosign):

```sh
gh release download --repo chadsr/oshbx \
  --pattern 'oshbx*' --pattern 'SHA256*'
sha256sum -c SHA256SUMS
identity="https://github.com/chadsr/oshbx/.github/workflows/release.yml"
cosign verify-blob --bundle SHA256SUMS.sigstore.json SHA256SUMS \
  --certificate-identity "$identity@refs/tags/vX.Y.Z" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

</details>

### Debian package

For Debian and Ubuntu, verify the package and install it:

```sh
gh attestation verify ./oshbx_X.Y.Z-1_all.deb --repo chadsr/oshbx \
  --signer-workflow chadsr/oshbx/.github/workflows/release.yml
sudo apt install ./oshbx_X.Y.Z-1_all.deb
```

To remove it, run `sudo apt remove oshbx`.

### Fedora package

```sh
gh attestation verify ./oshbx-X.Y.Z-1.noarch.rpm --repo chadsr/oshbx \
  --signer-workflow chadsr/oshbx/.github/workflows/release.yml
sudo dnf install ./oshbx-X.Y.Z-1.noarch.rpm
```

To remove it, run `sudo dnf remove oshbx`.

### Other systems

On Alpine, macOS, and any other Linux, verify the tarball, extract it, and link the command:

```sh
gh attestation verify ./oshbx_X.Y.Z.tar.gz --repo chadsr/oshbx \
  --signer-workflow chadsr/oshbx/.github/workflows/release.yml
mkdir -p ~/.local/share/oshbx
tar -xzf oshbx_X.Y.Z.tar.gz -C ~/.local/share/oshbx --strip-components=1
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

To remove it, run `rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx ~/.config/fish/completions/oshbx.fish`.

### Set up

A package puts the tree under `/usr/share/oshbx` and completes `oshbx` in bash, zsh, and fish.
A tarball puts it under `~/.local/share/oshbx`.
For a tarball, load the completions as the [docs describe](docs/src/install.md#completions).
The bundled agents and plugins are in that folder.
Turn them on with `oshbx plugins enable`.

## Quick start

Turn on an agent, a driver, and the plugins that bring the keys your agent needs, then set up OpenShell:

```sh
oshbx plugins enable claude docker pass anthropic
pass insert openshell/ANTHROPIC_API_KEY
oshbx setup && oshbx diagnose
```

Then start a session from your repository:

```sh
cd my-project
oshbx          # start a session with the default agent
oshbx claude   # start a session with a specific agent
```

The agent works in the sandbox, on a copy of your working tree.
When the session ends, `oshbx` merges its changes back into your working tree, uncommitted.
The [quick start](docs/src/quick-start.md) of the docs goes through each step.

## Usage

To bring the changes of a running session back, or to end it:

```sh
oshbx pull    # merge the changes of the sandbox into your working tree
oshbx stop    # pull, then stop the sandbox
```

The [Commands](docs/src/commands.md) page of the docs lists every command.

## Sessions

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other.
> One agent can influence another through shared files such as `AGENTS.md`.
> Don't enable two or more agents on a repository unless you trust them together.

## Writing a plugin

An agent or a plugin is a directory under `~/.config/oshbx/agents/` or `~/.config/oshbx/plugins/`, or a link to one.
An agent requires `plugin.sh`.
A plugin needs one of `plugin.sh`, `image/`, `network.yaml`, `sandbox.sh`, or `profile.yaml`.
For examples, see `plugins/skills`, `plugins/pass`, and `plugins/docker`.
The docs cover [writing a plugin](docs/src/writing-a-plugin.md) in full.

> [!CAUTION]
> Plugins share one shell with the core and with each other, with no isolation.
> Prefix every function and global with `<name>_`.

## Troubleshooting

Error messages print their own recovery step.
For the rest, see [Troubleshooting](docs/src/troubleshooting.md) in the docs.

## Uninstall

> [!CAUTION]
> Deleting a sandbox discards its unpulled changes.
> Run `oshbx pull <dir>` first on every repository with unsynced work.

<details>
<summary>The steps</summary>

1. Delete the sandboxes and their volumes:

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   oshbx prune --volumes
   docker volume ls -q | grep '^osb-' | xargs -r docker volume rm
   ```

   The first line also deletes a sandbox that holds unsynced work.
   Run the last line again if a volume is still in use.

2. Remove the package or the tarball:

   - Debian: `sudo apt remove oshbx`
   - Fedora: `sudo dnf remove oshbx`
   - Tarball: `rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx ~/.config/fish/completions/oshbx.fish`

3. Remove the images, the configuration, the state, and the temporary files:

   ```sh
   docker image ls --format '{{.Repository}}:{{.Tag}}' |
     grep '^oshbx-' | xargs -r docker image rm
   rm -rf ~/.config/oshbx ~/.local/state/oshbx-sync /tmp/oshbx
   ```

4. Delete the sync refs in each repository where you used oshbx:

   ```sh
   git for-each-ref --format='%(refname)' refs/oshbx-sync |
     xargs -r -n1 git update-ref -d
   ```

</details>

The [Uninstall](docs/src/uninstall.md) page of the docs lists what stays on the host.

## Development

To run oshbx from a checkout, clone the repository and link the script onto your `PATH`:

```sh
git clone https://github.com/chadsr/oshbx.git ~/.local/share/oshbx
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

Then follow [Set up](#set-up) as for a tarball.
A checkout also works as a dotfiles submodule.
Update it with `git pull`.
