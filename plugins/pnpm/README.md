# `pnpm` plugin

pnpm installs the dependencies of a pnpm project in the sandbox after each push, from its lockfile.

- **Needs on the host** nothing.
- **Needs in the sandbox** its layer.
  The layer brings `pnpm` at `/usr/local/bin/pnpm` and Node.js at `/usr/local/bin/node`, built for the libc of the base.
- **Declares** in `plugin.conf` a cache of pnpm, `after_push pnpm $TARGET` and `check_image pnpm`,
  in `network.yaml` the hosts pnpm downloads packages and Node.js from, and in `sandbox.sh` the command `oshbx_pnpm`,
  which installs the dependencies.

Turn it on with `oshbx plugins enable pnpm`.
The [pnpm](https://chadsr.github.io/oshbx/plugins/pnpm.html) page of the docs has more.

## The environment of a pnpm project

Each push runs `pnpm install --frozen-lockfile` when the checkout the session opens has a `pnpm-lock.yaml`.
Open the session where the `pnpm-lock.yaml` is.
A session opened below it doesn't install, and finds the install of the directory above through pnpm.
`--frozen-lockfile` installs what the lock names and leaves the lock and `package.json` as they are.
A lock out of date is a warning, and nothing is written.
A failure is a warning, and the session starts without the dependencies.
Run `pnpm install` inside the sandbox to see why.

The install goes into `node_modules`, in the checkout.
Git in the sandbox ignores that directory from then on, even when the repository doesn't ignore it.
A pull doesn't bring it to the machine, and the next push keeps it.

The scripts of the packages run, as pnpm runs them. pnpm 10 and later blocks the scripts of dependencies
unless the repository allowlists them in `pnpm-workspace.yaml`, and the plugin leaves that as it is.
A script that needs a host outside the rules of the plugin fails, and a `*.yaml` drop-in adds the host.

## The Node of the sandbox

The layer brings Node.js at one version, `26.15.0`.
The plugin doesn't read `.nvmrc`, `.node-version` or `engines`. pnpm decides what it needs itself.
`use-node-version` in `pnpm-workspace.yaml` is the way of pnpm. pnpm fetches that Node, and `pnpm run` uses it.
A bare `node` is the one of the layer.

## The cache

pnpm keeps its store, and the versions of itself it downloads, under `/sandbox/.local/share/pnpm`,
and `plugin.conf` caches that directory.
At the end of a session, and at each pull, oshbx saves it to the machine as one archive.
A replacement sandbox starts with the cache when its platform is the same,
and the push installs from it for what the repository added since.
On a machine with another processor or another libc, the cache of this one isn't used:
the first push downloads the packages again.

The archive is `~/.local/state/oshbx-sync/<sandbox>.state/sandbox/.local/share/pnpm.<arch>-<libc>.tgz`,
and the hash of the last save is in the file beside it, with `.hash` at the end.
It grows with the packages your repositories install. oshbx writes it again only when a file of the directory changed.
To drop it, remove those two files, or run `oshbx prune --state` for the sandboxes that are gone.

## The hosts

A sandbox can talk to the hosts that its policy names, and to no others.
`network.yaml` names the hosts pnpm downloads from: the npm registry, and nodejs.org.
The second is for the Node.js that a `use-node-version` names.
The rule is on `pnpm` alone.
A package on another host, such as a registry of your own, needs a rule of your own.

### Rules of your own

Write a `*.yaml` file in `pnpm.d/`, in the `plugins` directory of the oshbx config:
oshbx adds its entries to the policy after the ones of the plugin's own `network.yaml`,
and each key in it starts with `pnpm_`.
[Network rules](https://chadsr.github.io/oshbx/writing-a-plugin.html#network-rules) says the form.

To change an entry of the plugin, drop the entries of its file and write your own.
`pnpm.d/10-reset.conf` has the line `network` alone, and `pnpm.d/20-mine.yaml` the entries you want,
copied from the plugin's file and changed as you need.

```conf
network
```

```yaml
  pnpm_packages:
    name: The hosts pnpm downloads packages and Node.js from
    endpoints:
      # A scoped package reaches the registry as /@scope%2Fname.
      - host: registry.npmjs.org
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
        allow_encoded_slash: true
      - host: nodejs.org
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
```

The example shows the whole of `pnpm_packages`.
The file of the plugin has it too.
Copy what you want to keep.

## The layer

The executable is the one of the `pnpm` package on npm, built for x86_64 and aarch64 Linux with glibc and with musl.
The layer takes the one for the base, so it runs on the alpine base and on a base with glibc of your own.
After the build of the image, `pnpm --version` runs in it without a network.
