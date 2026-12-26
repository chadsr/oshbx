# `uv` plugin

uv installs the dependencies of a uv project in the sandbox after each push, from its lockfile.

- **Needs on the host** nothing.
- **Needs in the sandbox** `uv` at `/usr/local/bin/uv`.
  The layer brings it, built for the libc of the base.
  With `from=` or `template=` oshbx builds no layer, so the image has to bring `uv` itself.
- **Declares** in `plugin.conf` two caches of uv, `after_push uv $TARGET` and `check_image uv`,
  in `network.yaml` the hosts uv downloads packages and Pythons from, and in `sandbox.sh` the command `oshbx_uv`,
  which installs the dependencies.

Turn it on with `oshbx plugins enable uv`.
The [uv](https://chadsr.github.io/oshbx/plugins/uv.html) page of the docs has more.

## The environment of a uv project

Each push runs `uv sync --locked` when the checkout the session opens has a `uv.lock`.
Open the session where the `uv.lock` is.
A session opened below it doesn't install, and finds the install of the directory above through uv.
`--locked` installs what the lock names and leaves the lock and `pyproject.toml` as they are.
A lock out of date is a warning, and nothing is written.
A failure is a warning, and the session starts without the dependencies.
Run `uv sync` inside the sandbox to see why.

The install goes into `.venv`, in the checkout.
Git in the sandbox ignores that directory from then on, even when the repository doesn't ignore it.
A pull doesn't bring it to the machine, and the next push keeps it.

uv builds a package that has no wheel for the platform in the sandbox, which runs the build script of the package.
On alpine, a package without a wheel for musl fails the whole install, and the error of uv names the platform.
A base with glibc, through `base=`, is the way, and the layer runs on one.

## The cache

uv keeps what it downloads under `/sandbox/.cache/uv`, and the Pythons it manages under `/sandbox/.local/share/uv`.
`plugin.conf` caches both directories.
At the end of a session, and at each pull, oshbx saves each to the machine as one archive.
A replacement sandbox starts with the caches when its platform is the same,
and the push installs from them for what the repository added since.
On a machine with another processor or another libc, the cache of this one isn't used:
the first push downloads the packages again.

The archives are `~/.local/state/oshbx-sync/<sandbox>.state/sandbox/.cache/uv.<arch>-<libc>.tgz`
and `~/.local/state/oshbx-sync/<sandbox>.state/sandbox/.local/share/uv.<arch>-<libc>.tgz`,
and the hash of the last save is in the file beside each, with `.hash` at the end.
They grow with the packages your repositories install,
and with every Python one of them needs. oshbx writes one again only when a file of the directory changed.
To drop them, remove those files, or run `oshbx prune --state` for the sandboxes that are gone.

## The hosts

A sandbox can talk to the hosts that its policy names, and to no others.
`network.yaml` names the hosts uv downloads from: PyPI, and GitHub for the Pythons it manages.
The rule is on `uv` alone.
A dependency on another host, such as a Git repository on a forge of your own, needs a rule of your own.

### Rules of your own

Write a `*.yaml` file in `uv.d/`, in the `plugins` directory of the oshbx config:
oshbx adds its entries to the policy after the ones of the plugin's own `network.yaml`,
and each key in it starts with `uv_`.
[Network rules](https://chadsr.github.io/oshbx/writing-a-plugin.html#network-rules) says the form.

To change an entry of the plugin, drop the entries of its file and write your own.
`uv.d/10-reset.conf` has the line `network` alone, and `uv.d/20-mine.yaml` the entries you want,
copied from the plugin's file and changed as you need.

```conf
network
```

```yaml
  uv_packages:
    name: The hosts uv downloads packages and Pythons from
    endpoints:
      - host: pypi.org
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
      - host: files.pythonhosted.org
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
```

The example shows the first two hosts of `uv_packages`.
The file of the plugin has the whole of it.
Copy what you want to keep.

## The layer

The binary comes from the images of uv on `ghcr.io`, one built for musl and one for glibc,
and the layer takes the one for the base, so it runs on the alpine base and on a base with glibc of your own.
Renovate pins the digest of the index of each image.
After the build of the image, `uv --version` runs in it without a network.
