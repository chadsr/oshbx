# `mise` plugin

mise installs the tools of a repository in the sandbox after each push.

- **Needs on the host** nothing.
- **Needs in the sandbox** its layer.
  The layer brings `mise` at `/usr/local/bin/mise` and `/etc/profile.d/mise.sh`
  and puts the shims first on the PATH of a login shell.
- **Declares** a network fragment, `network.yaml`, with the hosts mise downloads tools from, and `oshbx_mise`,
  the sandbox command that installs the tools.

Turn it on with `oshbx plugins enable mise`.
The [mise](https://chadsr.github.io/oshbx/plugins/mise.html) page of the docs has more.
