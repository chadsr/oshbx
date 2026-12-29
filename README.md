# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**A CLI wrapper for agents in OpenShell, with plugins and automatic git sync.**

[Install](#installation) · [Quick start](#quick-start) · [Usage](#usage) · [Docs](https://chadsr.github.io/oshbx/)

oshbx runs an agent in a sandbox, on a copy of your git working tree.
When the session ends, it merges the changes of the agent back into your working tree.
They come back uncommitted, so you read the diff before you commit.

It wraps the `openshell` command: OpenShell runs the sandbox,
and [its documentation](https://docs.nvidia.com/openshell/latest/about/overview/) explains how it works.

## Features

- **One sandbox per repository**, shared by the harnesses that you enable.
  A harness is the command-line tool of an agent, such as Claude Code or Codex.
- **Harnesses and plugins are directories** that bring their own hooks, image layer, and network rules.
- **Changes come back as a three-way merge**, uncommitted, on top of your own uncommitted work.

## What it decides for you

- **A small sandbox.**
  Alpine, bash and git, one user, and nothing an agent doesn't need.
- **The network starts closed.**
  A plugin opens a host, for one program.
- **The agent writes in its copy of your tree and in its home directory.**
  The agent can't change the system files.
- **Keys stay with OpenShell.**
  The sandbox works with a placeholder for each key.
- **The agent doesn't ask before it acts,** because the sandbox is the guard.
- **Telemetry and auto-updates are off,** and an agent keeps its logins from one session to the next.

## Requirements

- **Linux** on x86_64 or aarch64, or **macOS** on Apple Silicon.
- **Bash 4.4+**, `flock`, `jq`, and git 2.38+.
- **OpenShell**, which you install separately with its
  [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).
- **Docker or Podman**, which OpenShell uses to run the sandbox.
- **`allow_driver_config = true` in `gateway.toml`**, for a plugin that mounts a volume, such as `docker-mcp`.
  [Volumes](https://chadsr.github.io/oshbx/configuration.html#volumes) says why.

The details, with the packages to install on macOS, are in [Install](docs/src/install.md).

## Installation

Download the file for your system from the [releases](https://github.com/chadsr/oshbx/releases/latest),
where `X.Y.Z` stands for the version.

### Debian package

```sh
sudo apt install ./oshbx_X.Y.Z-1_all.deb
```

### Fedora package

```sh
sudo dnf install ./oshbx-X.Y.Z-1.noarch.rpm
```

### Other systems

On Alpine, macOS, and any other Linux, extract the tarball and link the command:

```sh
mkdir -p ~/.local/share/oshbx
tar -xzf oshbx_X.Y.Z.tar.gz -C ~/.local/share/oshbx --strip-components=1
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

<details>
<summary>Verify a download before you use it</summary>

Each release comes with the checksums of its files.
It also has a signature of the checksums, and a build attestation of each file.
To check the checksums and the signature, you need `gh` and [cosign](https://github.com/sigstore/cosign):

```sh
gh release download --repo chadsr/oshbx \
  --pattern 'oshbx*' --pattern 'SHA256*'
sha256sum -c SHA256SUMS
identity="https://github.com/chadsr/oshbx/.github/workflows/release.yml"
cosign verify-blob --bundle SHA256SUMS.sigstore.json SHA256SUMS \
  --certificate-identity "$identity@refs/tags/vX.Y.Z" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

To check the attestation of the file that you install, run `gh attestation verify` on it before the install command:

```sh
gh attestation verify ./oshbx_X.Y.Z-1_all.deb --repo chadsr/oshbx \
  --signer-workflow chadsr/oshbx/.github/workflows/release.yml
```

The command takes the Fedora package and the `.tar.gz` tarball the same way.

</details>

### Set up

A package puts the tree of oshbx under `/usr/share/oshbx` and completes `oshbx` in bash, zsh, and fish.
A tarball puts it under `~/.local/share/oshbx`.
For a tarball, load the completions as the [docs describe](docs/src/install.md#completions).
Turn the bundled plugins on with `oshbx plugins enable NAME...`.

## Quick start

Turn on a harness, a driver, and the plugins that bring the keys your agent needs, then set up OpenShell:

```sh
oshbx plugins enable claude docker pass anthropic
pass insert openshell/ANTHROPIC_API_KEY
oshbx setup && oshbx diagnose
```

Then start a session.
Run the command from your repository:

```sh
cd my-project
oshbx          # start a session with the default harness
oshbx claude   # start a session with a specific harness
```

The agent works in the sandbox, on a copy of your working tree.
When the session ends, oshbx merges its changes back into your working tree, uncommitted.

The [quick start](docs/src/quick-start.md) of the docs goes through each step and shows what you see.

## Usage

To bring the changes of a running session back, or to end it:

```sh
oshbx pull    # merge the changes of the sandbox into your working tree
oshbx stop    # pull, then stop the sandbox
```

The [Commands](docs/src/commands.md) page of the docs lists every command.

## Security

The sandbox stands between the agent and your machine.
It protects the machine from an agent that's buggy, or misled by something it reads.
It doesn't protect you from what you allow:

> [!WARNING]
>
> - **The agent doesn't ask before it acts.** Read the diff before you commit.
> - **Agents on one repository share a sandbox** and aren't isolated from each other.
>   Don't enable two or more agents on one repository unless you trust them together.
> - **Plugins run on your machine as you.**
>   A bundled plugin runs without asking for trust, and a plugin of your own asks for your trust once,
>   when you enable it.
> - **A plugin gives the agent its host.**
>   With `github` on, the agent can act on GitHub as you.

The [Security](docs/src/security.md) page of the docs shows the boundaries in one picture.

## Writing a plugin

A plugin is a directory under `~/.config/oshbx/plugins/`, and `oshbx plugins enable NAME` turns it on.
The docs cover [writing a plugin](docs/src/writing-a-plugin.md) in full, from its files to its hooks and network rules.

## Troubleshooting

Error messages print their own recovery step.
For the rest, see [Troubleshooting](docs/src/troubleshooting.md) in the docs.

## Uninstall

> [!CAUTION]
> Deleting a sandbox discards its unpulled changes.
> Run `oshbx pull <dir>` first on every repository with unsynced work.

The [Uninstall](docs/src/uninstall.md) page of the docs lists the steps and what stays on the host.

## Development

To run oshbx from a checkout, clone the repository and link the script onto your `PATH`:

```sh
git clone https://github.com/chadsr/oshbx.git ~/.local/share/oshbx
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

Then follow [Set up](#set-up) as for a tarball.
A checkout also works as a dotfiles submodule.
Update it with `git pull`.
