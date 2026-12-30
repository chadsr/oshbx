# `npm` plugin

npm installs the dependencies of an npm project in the sandbox after each push, from its lockfile.

- **Needs on the host** nothing.
- **Needs in the sandbox** its layer.
  The layer brings Node.js at `/usr/local/bin/node` and `npm` at `/usr/local/bin/npm`, built for the libc of the base.
- **Declares** in `plugin.conf` a cache of npm, `after_push npm $TARGET` and `check_image npm`,
  in `network.yaml` the registry npm downloads packages from, and in `sandbox.sh` the command `oshbx_npm`,
  which installs the dependencies.

Turn it on with `oshbx plugins enable npm`.
The [npm](https://chadsr.github.io/oshbx/plugins/npm.html) page of the docs has more.

## The environment of an npm project

Each push runs `npm ci` when the checkout the session opens has a `package-lock.json`.
Open the session where the `package-lock.json` is.
A session opened below it doesn't install, and finds the install of the package above through npm.
`npm ci` needs a lock, installs what it names and leaves the lock and `package.json` as they are.
A lock out of date is a warning, and nothing is written.
A failure is a warning, and the session starts without the dependencies.
Run `npm ci` inside the sandbox to see why.

`npm ci` removes `node_modules` and writes it again at each push, from the cache, with no download.
Git in the sandbox ignores that directory from then on, even when the repository doesn't ignore it.
A pull doesn't bring it to the machine, and the next push keeps it.

The scripts of the packages run, as npm runs them.
A script that needs a host outside the rules of the plugin fails the whole install,
and a `*.yaml` drop-in adds the host.

## The Node of the sandbox

The layer brings Node.js at one version, `26.15.0`.
The plugin doesn't read `.nvmrc`, `.node-version` or `engines`. npm decides what it needs itself.
With `engine-strict` set, an install on another Node fails, naming the version npm wants.

## The cache

npm keeps what it downloads under `/sandbox/.npm/_cacache`, and `plugin.conf` caches that directory.
The logs npm writes at each run stay outside it.
At the end of a session, and at each pull, oshbx saves it to the machine as one archive.
A replacement sandbox starts with the cache when its platform is the same,
and the push installs from it for what the repository added since.
On a machine with another processor or another libc, the cache of this one isn't used:
the first push downloads the packages again.

The archive is `~/.local/state/oshbx-sync/<sandbox>.state/sandbox/.npm/_cacache.<arch>-<libc>.tzst`,
and the hash of the last save is in the file beside it, with `.hash` at the end.
It grows with the packages your repositories install. oshbx writes it again only when a file of the directory changed.
To drop it, remove those two files, or run `oshbx prune --state` for the sandboxes that are gone.

## The hosts

A sandbox can talk to the hosts that its policy names, and to no others.
`network.yaml` names the registry npm downloads packages from. npm downloads in `node`,
so the rule is on `/usr/local/bin/node`, and every `node` process has it.
A package on another host, such as a registry of your own, needs a rule of your own.

### Rules of your own

Write a `*.yaml` file in `npm.d/`, in the `plugins` directory of the oshbx config. oshbx adds its entries to the policy
after the ones of the plugin's own `network.yaml`, and each key in it starts with `npm_`.
[Network rules](https://chadsr.github.io/oshbx/writing-a-plugin.html#network-rules) says the form.

To change an entry of the plugin, drop the entries of its file and write your own.
`npm.d/10-reset.conf` has the line `network` alone, and `npm.d/20-mine.yaml` the entries you want,
copied from the plugin's file and changed as you need.

```conf
network
```

```yaml
  npm_packages:
    name: The registry npm downloads packages from
    endpoints:
      # A scoped package reaches the registry as /@scope%2Fname.
      - host: registry.npmjs.org
        port: 443
        protocol: rest
        access: read-only
        enforcement: enforce
        allow_encoded_slash: true
```

The example shows the whole of `npm_packages`.
The file of the plugin has it too.
Copy what you want to keep.

## The layer

`node` comes from the images of Node.js on Docker Hub, pinned by digest.
One image is for musl and one for glibc, and the layer takes the one for the base.
`npm` is JavaScript, the same on both.
The layer runs on the alpine base and on a base with glibc of your own.
After the build of the image, `npm --version` runs in it without a network.
