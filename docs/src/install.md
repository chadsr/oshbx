# Install

## Requirements

- **Linux** on x86_64 or aarch64, with coreutils and findutils from GNU or busybox, as on Alpine.
  **macOS** on Apple Silicon with Docker Desktop or alternatives.

- **Bash 4.4 or later**, `flock`, `jq`, and git 2.38 or later.
  On macOS, install `bash`, `flock`, and `jq` with `brew install bash flock jq`.
  Homebrew's bash must come first on `PATH`, since oshbx runs the first `bash` it finds.

- **OpenShell**, for the `openshell` command and its gateway.
  To install both, see the [installation guides](https://docs.nvidia.com/openshell/latest/about/installation).

- **Docker or Podman**, to use the `docker` or the `podman` plugin.
  The gateway must use it as its `compute_driver`.

- **`allow_driver_config = true` in `gateway.toml`**, for a plugin that mounts a volume, such as `docker-mcp`.
  [Volumes](configuration.md#volumes) says what that switch opens.

## Download

Download the file for your system from the [releases](https://github.com/chadsr/oshbx/releases/latest).
`X.Y.Z` stands for the version of the release.

### Verify a download

A release also has checksums and signatures.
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
For the rest, see [Uninstall](uninstall.md).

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

## What goes where

| What | Where |
| --- | --- |
| The tree of oshbx | `/usr/share/oshbx` from a package, or `~/.local/share/oshbx` from a tarball |
| Your settings and your plugins | `~/.config/oshbx/`, see [Configuration](configuration.md) |

oshbx builds the sandbox image from the bundled `alpine` base, unless `~/.config/oshbx/bases/` holds a base of your own.

The [Quick start](quick-start.md) shows how to run a first session.
