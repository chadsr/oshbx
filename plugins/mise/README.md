# `mise` plugin

mise installs the tools of a repository in the sandbox at the push that needs it.

- **Needs on the host** nothing.
- **Needs in the sandbox** its layer.
  The layer brings `mise` at `/usr/local/bin/mise` and `/etc/profile.d/mise.sh`
  and puts the shims first on the PATH of a login shell.
- **Declares** in `plugin.conf` a cache of the tools, `after_push mise $TARGET` and `check_image mise`,
  in `network.yaml` the hosts mise downloads tools from, and in `sandbox.sh` the command `oshbx_mise`,
  which installs the tools.

Turn it on with `oshbx plugins enable mise`.
The [mise](https://chadsr.github.io/oshbx/plugins/mise.html) page of the docs has more.

## The tools of a repository

Each push runs `mise trust` when the checkout has a mise config.
The config can be `mise.toml`, `.mise.toml`, `.mise/config.toml`, or `.config/mise.toml`.
The first push into a sandbox runs `mise install` too.
A later push runs it when a config or `mise.lock` changed since the last install in
that sandbox. oshbx compares their checksums with the record of the last install,
`/sandbox/.local/share/mise/.oshbx-inputs`.
The record is beside the cache of the tools, and a new sandbox has none.
A failure is a warning, and the session starts without the tools.
Run `mise install` inside the sandbox to see why.

## The tools are a cache

The tools go under `/sandbox/.local/share/mise/installs`, and `plugin.conf` caches that directory.
At the end of a session, and at each pull, oshbx saves it to the machine as one archive.
A replacement sandbox starts with the tools of the cache when its platform is the same.
Its first push runs `mise install` for what the repository added since, as it has no record of an install.
On a machine with another processor or another libc, the cache of this one isn't used:
the first push installs the tools again.

The archive is `~/.local/state/oshbx-sync/<sandbox>.state/sandbox/.local/share/mise/installs.<arch>-<libc>.tzst`,
and the hash of the last save is in the file beside it, with `.hash` at the end.
It grows with the tools your repositories install.
One runtime takes a few MiB, and several take hundreds. oshbx writes it again only when a file of the directory changed.
To drop it, remove those two files, or run `oshbx prune --state` for the sandboxes that are gone.

## The hosts

A sandbox can talk to the hosts that its policy names, and to no others.
`network.yaml` names the hosts mise downloads from.
They include its registry, GitHub releases, PyPI, nodejs.org, and more.

### Rules of your own

A tool that downloads from a host the plugin doesn't name needs a rule of your own.
Write a `*.yaml` file in `mise.d/`, in the `plugins` directory of the oshbx config. oshbx adds its entries to the policy
after the ones of the plugin's own `network.yaml`, and each key in it starts with `mise_`.
[Network rules](https://chadsr.github.io/oshbx/writing-a-plugin.html#network-rules) says the form.

To change an entry of the plugin, drop the entries of its file and write your own.
`mise.d/10-reset.conf` has the line `network` alone, and `mise.d/20-mine.yaml` the entries you want,
copied from the plugin's file and changed as you need.

```conf
network
```

```yaml
  mise_tools:
    name: The hosts mise downloads tools from
    endpoints:
      - host: mise-versions.jdx.dev
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
        allow_encoded_slash: true
      - host: mise.jdx.dev
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
```

The example shows the start of `mise_tools`.
The file of the plugin has the whole of it, and `mise_cargo` and `mise_vale` too: copy what you want to keep.

## The layer

The binary comes from `ghcr.io/jdx/mise`, pinned by digest.
It's built for musl and statically linked, so it runs on the alpine base and on a base of your own.
After the build of the image, `mise --version` runs in it without a network.
