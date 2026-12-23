# oshbx

[![CI](https://github.com/chadsr/oshbx/actions/workflows/ci.yml/badge.svg)](https://github.com/chadsr/oshbx/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/chadsr/oshbx/graph/badge.svg?token=4EVTB987XA)](https://codecov.io/gh/chadsr/oshbx)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**An opinionated CLI wrapper for agents in OpenShell, with plugins and automatic git sync.**

[Install](#installation) · [Quick start](#quick-start) · [Usage](#usage) · [Docs](https://chadsr.github.io/oshbx/)

oshbx wraps the `openshell` command.
It pushes your git working tree into a sandbox and starts one or more agents there.
When the session ends, it merges the changes of an agent back into your working tree.

## Features

- **One sandbox per repository**, shared by the harnesses you enable.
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

- **Linux** on x86_64 or aarch64, with coreutils and findutils from GNU or busybox, as on Alpine.
  **macOS** on Apple Silicon with Docker Desktop works too.

- **Bash 4.4+**, `flock`, `jq`, and git 2.38+.
  On macOS, install `bash`, `flock`, and `jq` with `brew install bash flock jq`.
  Homebrew's bash must come first on `PATH`, since oshbx runs the first `bash` it finds.

- **OpenShell**, for the `openshell` command and its gateway.
  To install both, see the official [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).

- **Docker or Podman**, to use the `docker` or `podman` plugin.
  The gateway must use it as its `compute_driver`.

- **`tar` and `gzip` in the sandbox**, for a plugin that persists or caches a directory.
  The alpine base brings them through busybox.
  A sandbox of your own that lacks one saves nothing of these directories and says so.
  Add it to the image of the sandbox, as a layer of a plugin of your own does with `apk add`.

- **`allow_driver_config = true` in `gateway.toml`**, for a plugin that mounts a volume, such as `docker-mcp`.
  That switch lets oshbx pass the settings of the compute driver to the gateway.
  [Volumes](https://chadsr.github.io/oshbx/configuration.html#volumes) explains.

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
Turn the bundled plugins on with `oshbx plugins enable NAME...`.

## Quick start

Turn on a harness, a driver, and the plugins that bring the keys your agent needs, then set up OpenShell:

```sh
oshbx plugins enable claude docker pass anthropic
pass insert openshell/ANTHROPIC_API_KEY
oshbx setup && oshbx diagnose
```

Then start a session from your repository:

```sh
cd my-project
oshbx          # start a session with the default harness
oshbx claude   # start a session with a specific harness
```

The agent works in the sandbox, on a copy of your working tree.
When the session ends, `oshbx` merges its changes back into your working tree, uncommitted.
With two or more harnesses on, set the default first: `oshbx plugins harness default NAME`.
With two or more credential plugins on, set the default the same way: `oshbx plugins credential default NAME`.
The [quick start](docs/src/quick-start.md) of the docs goes through each step.

## Usage

To bring the changes of a running session back, or to end it:

```sh
oshbx pull    # merge the changes of the sandbox into your working tree
oshbx stop    # pull, then stop the sandbox
```

The [Commands](docs/src/commands.md) page of the docs lists every command.

## Security

The sandbox stands between the agent and your machine.
It protects the machine from an agent that is buggy, or misled by something it reads.

It doesn't protect you from what you allow:

- **The agent doesn't ask before it acts.** Read the diff before you commit.
- **Agents on one repository share a sandbox** and aren't isolated from each other.
- **Plugins run on your machine as you.**
  A bundled plugin is trusted with oshbx.
  A plugin of your own asks for your trust once, at `oshbx plugins enable NAME`,
  and again when one of its files changes.
  `oshbx plugins wants NAME` shows the wants of a plugin before you turn it on.
  Turn on the ones you trust and leave the rest off.
- **A plugin gives the agent its host.**
  With `github` on, the agent can act on GitHub as you.

The [Security](docs/src/security.md) page of the docs shows the boundaries in one picture.

## Sessions

Don't enable two or more agents on a repository unless you trust them together: they share one sandbox.
The [Sessions](docs/src/sessions.md) page of the docs says what sharing costs.

## Writing a plugin

A plugin is a directory under `~/.config/oshbx/plugins/`.
Links to a directory elsewhere work too.
It's on when `plugins=` in `config` names it, which `oshbx plugins enable NAME` writes.
It needs one of `plugin.conf`, `plugin.sh`, `image/`, `network.yaml`, `sandbox.sh`, or `profile.yaml`.
`plugin.conf` holds the declarations as data: what a session of the plugin runs, what it mounts, keeps,
copies and checks.
A harness is a plugin whose `plugin.conf` holds a `harness` line.
A credential plugin defines `<name>_credential` in its `plugin.sh`.
To change a plugin, write a drop-in in `plugins/<name>.d/`.
The files of the plugin stay as they are.

A plugin with a `plugin.sh` shares one shell with the core and with each other.
Plugins are not isolated: prefix every function and global with `<name>_`.
A plugin without one doesn't run code of its own on your machine.
Of the bundled plugins, `docker`, `podman`, `pass`, `keychain-macos`,
`secret-service-linux` and `openspec` have a `plugin.sh`.
For examples, see `plugins/skills`, `plugins/pass`, and `plugins/claude`.
The docs cover [writing a plugin](docs/src/writing-a-plugin.md) in full.

## Troubleshooting

Error messages print their own recovery step.
For the rest, see [Troubleshooting](docs/src/troubleshooting.md) in the docs.

## Uninstall

Deleting a sandbox discards its unpulled changes.
Run `oshbx pull <dir>` first on every repository with unsynced work.

<details>
<summary>The steps</summary>

1. Delete the sandboxes and their saved state:

   ```sh
   for name in $(oshbx ls | cut -f1); do openshell sandbox delete "$name"; done
   oshbx prune --state
   ```

   The first line also deletes a sandbox that holds unsynced work.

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
