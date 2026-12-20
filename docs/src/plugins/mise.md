# `mise` plugin

mise installs the tools of a repository in the sandbox after each push.

- **Needs on the host** nothing.
- **Needs in the sandbox** its layer.
  The layer brings `mise` at `/usr/local/bin/mise` and `/etc/profile.d/mise.sh`
  and puts the shims first on the PATH of a login shell.
- **Declares** a network fragment, `network.yaml`, with the hosts mise downloads tools from, and `oshbx_mise`,
  the sandbox command that installs the tools.

## The tools of a repository

Each push installs the tools of the repository when the checkout has a mise config.
The config can be `mise.toml`, `.mise.toml`, `.mise/config.toml`, or `.config/mise.toml`.
Then the sandbox runs `mise trust && mise install`.
A failure is a warning, and the session starts without the tools.
Run `mise install` inside the sandbox to see why.

The tools go under `/sandbox/.local/share/mise`, which isn't persisted.
A replacement sandbox installs them again at its first push.

## The hosts

A sandbox can talk to the hosts that its policy names, and to no others.
`network.yaml` names the hosts mise downloads from.
They include its registry, GitHub releases, PyPI, nodejs.org, and more.
A tool that downloads from elsewhere needs that host in a `network.yaml` of your own.

## The layer

The binary comes from `ghcr.io/jdx/mise`, pinned by digest.
It's built for musl and statically linked, so it runs on the alpine base and on a base of your own.
After the build of the image, `mise --version` runs in it without a network.
