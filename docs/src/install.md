# Install

## Requirements

- **Linux** on x86_64 or aarch64, with coreutils and findutils from GNU or busybox, as on Alpine.
  **macOS** on Apple Silicon, with Docker Desktop or an alternative.

- **Bash 4.4 or later**, `flock`, `jq`, and git 2.38 or later.
  On macOS, install them with `brew install bash flock jq`.
  Homebrew's bash must come first on `PATH`, because oshbx runs the first `bash` it finds.

- **OpenShell**, for the `openshell` command and its gateway.
  The [installation guides of OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) cover both.
  Its [support matrix](https://docs.nvidia.com/openshell/latest/about/support-matrix) says which releases it supports.

- **Docker or Podman**, for the `docker` or the `podman` plugin.
  The gateway of OpenShell must use it as its `compute_driver`.
  The page of OpenShell on its
  [gateway configuration file](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/configuration) says how to
  set it.
  The [support matrix of OpenShell](https://docs.nvidia.com/openshell/latest/about/support-matrix) gives the versions of
  Docker and Podman, and the kernel that the host needs.

- **`allow_driver_config = true` in `gateway.toml`**, for a plugin that mounts a volume, such as `docker-mcp`.
  The switch lets oshbx pass the mounts to Docker or Podman.
  OpenShell documents it too, in its
  [gateway configuration file](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/configuration), and
  [Volumes](configuration.md#volumes) says when oshbx needs it.

A plugin that persists or caches a directory needs `tar` and `zstd` in the sandbox.
The bundled `alpine` base brings both.
An image of your own that lacks one saves nothing of these directories, and says so.
Add it to the image, as a layer of a plugin does with `apk add`.

## Install

Download the file for your system from the [releases](https://github.com/chadsr/oshbx/releases/latest).
`X.Y.Z` stands for the version of the release.
Each release has a Debian package, a Fedora package, and a tarball.

### Debian package

For Debian and Ubuntu, use the package.
Install it with `apt`, as shown below.

```sh
sudo apt install ./oshbx_X.Y.Z-1_all.deb
```

To remove the package, run `sudo apt remove oshbx`.

### Fedora package

```sh
sudo dnf install ./oshbx-X.Y.Z-1.noarch.rpm
```

To remove the package, run `sudo dnf remove oshbx`.

### Other systems

On Alpine, macOS, and any other Linux, extract the tarball and link the command:

```sh
mkdir -p ~/.local/share/oshbx
tar -xzf oshbx_X.Y.Z.tar.gz -C ~/.local/share/oshbx --strip-components=1
mkdir -p ~/.local/bin && ln -s ~/.local/share/oshbx/oshbx ~/.local/bin/oshbx
```

To remove it, run `rm -rf ~/.local/bin/oshbx ~/.local/share/oshbx ~/.config/fish/completions/oshbx.fish`.
For the rest, see [Uninstall](uninstall.md).

Each file comes with a checksum, a signature, and a build attestation that you can check before you install it.
See [Verify a download](#verify-a-download).

## Completions

A package enables completion in bash, zsh, and fish.
For a tarball, load them yourself.
The comment after a line gives the file of the shell that loads it:

```sh
src=~/.local/share/oshbx
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"

source <(oshbx completion bash) # ~/.bashrc
fpath=("$src/completions" $fpath) # ~/.zshrc, before compinit
mkdir -p "$cfg/fish/completions" &&
  oshbx completion fish > "$cfg/fish/completions/oshbx.fish"
```

## Check the installation

```sh
oshbx --version
```

Then follow the [Quick start](quick-start.md), which turns the plugins on and sets up OpenShell.

## Verify a download

Each release comes with the checksums of its files in `SHA256SUMS`, a signature of the checksums,
and a build attestation of each file.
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

## What goes where

| What | Where |
| --- | --- |
| The tree of oshbx | `/usr/share/oshbx` from a package, or `~/.local/share/oshbx` from a tarball |
| Your settings and your plugins | `~/.config/oshbx/`, see [Configuration](configuration.md) |

oshbx builds the sandbox image from the bundled `alpine` base,
unless `base=` in `config` names a base in `~/.config/oshbx/bases/`.
