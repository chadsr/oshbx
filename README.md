# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**A CLI wrapper for agents in OpenShell, with plugins and automatic git sync.**

[Install](#installation) · [Quick start](#quick-start) · [Usage](#usage) · [Docs](https://chadsr.github.io/oshbx/)

oshbx runs an agent in a sandbox, on a copy of your git working tree.
When the session ends, oshbx merges the agent's changes back into your working tree.
It leaves them uncommitted, so you can read the diff before you commit. oshbx wraps the `openshell` command.
OpenShell runs the sandbox, and [its documentation](https://docs.nvidia.com/openshell/latest/about/overview/) explains
how it works.

## Features

- **One sandbox per repository.**
  Every harness you enable on a repository runs in the same sandbox.
  A harness is the command-line tool of an agent, such as Claude Code or Codex.
- **Harnesses and plugins are directories.**
  Each one brings its own hooks, image layer, and network rules.
- **Changes come back as a three-way merge.** oshbx merges the agent's work into your working tree,
  on top of your own uncommitted changes, and leaves the result uncommitted.

## What you get by default

- **A small sandbox.**
  The image is Alpine with bash, git, the GNU command-line tools, and `make`, `curl`, `jq` and `rg`.
  It has one user, and nothing an agent doesn't need.
- **The network starts closed.**
  Nothing in the sandbox has network access until a plugin you enable opens one host, for one program.
- **The agent writes in its copy of your tree and in its home directory.** It can't change the system files.
- **Your keys stay with OpenShell.**
  The sandbox only gets a placeholder for each key.
- **The agent doesn't ask before it acts.**
  The sandbox is the guard, so read the diff before you commit.
- **Telemetry and auto-updates are off.**
  An agent keeps its logins from one session to the next.

## Requirements

- **Linux** on x86_64 or aarch64, or **macOS** on Apple Silicon.
- **Bash 4.4+**, `flock`, `jq`, and git 2.38+.
- **OpenShell**, which you install separately with its
  [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).
- **Docker or Podman**, which OpenShell uses to run the sandbox.
- **`allow_driver_config = true` in `gateway.toml`**, for a plugin that mounts a volume, such as `docker-mcp`.
  The [Volumes](https://chadsr.github.io/oshbx/configuration.html#volumes) section of the docs says why.

The [Install](docs/src/install.md) page has the details, including the packages to install on macOS.

## Installation

Download the file for your system from the [releases](https://github.com/chadsr/oshbx/releases/latest).
In the commands below, `X.Y.Z` stands for the version.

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

The same command works for the Fedora package and the `.tar.gz` tarball.

</details>

### Set up

With a package, oshbx is installed under `/usr/share/oshbx`, and its completions work in bash, zsh, and fish.
With a tarball, it is installed under `~/.local/share/oshbx`.
Then load the completions as the [docs describe](docs/src/install.md#completions).
Turn on the bundled plugins you need with `oshbx plugins enable NAME...`.

## Quick start

Turn on a harness, a driver such as `docker`, and the plugins that provide the keys your agent needs.
Then set up OpenShell:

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
When the session ends, oshbx merges its changes back into your working tree without committing them.

The [Quick start](docs/src/quick-start.md) page of the docs walks through each step and shows what you see.

## Usage

To bring the changes of a running session back, or to end it:

```sh
oshbx pull    # merge the changes of the sandbox into your working tree
oshbx stop    # pull, then stop the sandbox
```

The [Commands](docs/src/commands.md) page of the docs lists every command.

## Security

The sandbox sits between the agent and your machine.
It protects your machine from an agent that's buggy, or one that was misled by something it read.
It doesn't protect you from the things you allow:

> [!WARNING]
>
> - **The agent doesn't ask before it acts.** Read the diff before you commit.
> - **Agents on one repository share a sandbox** and aren't isolated from each other.
>   Don't enable two or more agents on one repository unless you trust them together.
> - **Plugins run on your machine as you.**
>   A bundled plugin runs without asking for trust, and a plugin of your own asks for your trust once,
>   when you enable it.
> - **A plugin can give the agent access to an outside service.**
>   With `github` on, the agent can act on GitHub as you.

The [Security](docs/src/security.md) page of the docs shows these boundaries in one diagram.

## Writing a plugin

A plugin is a directory under `~/.config/oshbx/plugins/`, and `oshbx plugins enable NAME` turns it on.
The docs cover [writing a plugin](docs/src/writing-a-plugin.md) in full, from its files to its hooks and network rules.

## Troubleshooting

Every error message tells you how to recover.
For anything else, see [Troubleshooting](docs/src/troubleshooting.md) in the docs.

## Uninstall

> [!CAUTION]
> Deleting a sandbox discards any changes you haven't pulled from it.
> Run `oshbx pull <dir>` first on every repository that still has unpulled work.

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
