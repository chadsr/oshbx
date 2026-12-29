# Proposal

## Why

A repository says what it needs in a lockfile: `uv.lock`, `pnpm-lock.yaml` or `package-lock.json`.
In the sandbox the agent finds the lock and none of what it names.
The first thing every session does by hand is an install that the base can't even start.
The base has neither Python nor Node.js in it.

Nothing built on the host can stand in.
A venv is bound to the interpreter of the host, and `node_modules` to its platform and its libc.
The host is often glibc or macOS, where the base of oshbx is musl.
A lockfile lists the package of every platform, so it installs anywhere.

`oshbx-plugin-model` brings what this needs:
a command that runs in the sandbox after each push and a directory a sandbox gets back on its platform.
It also brings a layer with a check. mise is its first plugin of the kind.
This change adds the three that install what a lockfile names, on every driver, with no code on the host.

## What Changes

- **Bundled plugins `uv`, `pnpm` and `npm`, one tool each, off until turned on.**
  Each is a `plugin.conf` and a `sandbox.sh`.
  None has a `plugin.sh`, so none runs code on the host.
- **The lockfile defines the install.**
  When the checkout the session opens has its lockfile, each push installs from it in the sandbox, after the upload:
  `uv sync --locked`, `pnpm install --frozen-lockfile` and `npm ci`.
  The install never writes the lock.
  Without the lockfile nothing of the kind runs.
- **The scripts of the packages run**,
  as each tool runs them by default. pnpm has a separate rule for the scripts of dependencies.
- **A failure is a warning.** oshbx prints what the sandbox said, and the session starts without the dependencies.
  Where the image of the sandbox has no tool, as with `from=` or `template=` on an image without it,
  the warning says so.
- **The install stays in the sandbox.**
  `.venv` and `node_modules` go into the checkout, and git in the sandbox ignores them from then on.
  A pull doesn't bring them, and the next push doesn't remove them.
- **The cache of each tool comes back on the same platform.**
  `cache` lines name where each tool keeps what it downloads, the Pythons uv manages among them.
  A replacement sandbox starts with them.
  The install then runs from the cache on Docker, on Podman, and with `from=` or `template=` alike.
- **Layers with the tool, built for the libc of the base.** uv and pnpm take their musl
  or glibc build from the base. pnpm and npm bring Node.js, which the scripts of the packages need.
  `check_image` runs each tool in the final image.
- **Network rules per tool**, bound to the binary that downloads.
  PyPI and GitHub are for uv.
  The npm registry and nodejs.org are for pnpm.
  For npm, the rules go through `node`, the process it downloads in.
  The README of each shows the drop-in that adds a host or drops the rules that come with the plugin.
- **Checks in CI**: the tools in the final image and the three layers on an image with glibc.
  For each plugin, CI also runs a real install whose cache a replacement sandbox runs from.
- Non-goals: a session opened below the lockfile and an install without a lockfile.
  Also out are a cache shared between sandboxes and a Node of `.nvmrc`, `.node-version` or `engines`.
  An instruction line for the agent and a variable for an install are out too.

Nothing is **BREAKING**.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `bundled-plugins`: `uv`, `pnpm` and `npm` install what a lockfile names after each push, keep their caches,
  bring a layer and network rules, and their install stays in the sandbox.

## Impact

- **Code:** `plugins/uv/`, `plugins/pnpm/` and `plugins/npm/` are new: `plugin.conf`, `sandbox.sh`, `network.yaml`,
  `image/` and `README.md`, and a `package.json` with its lock for pnpm.
  The core itself is unchanged.
- **Tests:** `tests/bundled-plugins.bats` and `tests/sandbox-policy.bats`, with mocks in `tests/bin/`;
  `integration/image/sandbox-image.bats`, `integration/gateway/state.bats`,
  `integration/gateway/push.bats` and the list of mocks of its helper.
- **Docs:** the page of each plugin and the table of `plugins.md` and `SUMMARY.md`.
  The Purpose of `bundled-plugins` is edited by hand.
- **Renovate:** the executables of pnpm move as one release.
- **Policy:** the policy of a sandbox with a plugin on allows PyPI, the npm registry or nodejs.org from that tool.
- **Saved state:** a session that fills a cache saves it at its end, which takes about 16 seconds per gigabyte.
- **Order:** `oshbx-plugin-model` is archived.
  It brings `after_push`, `cache` and `check_image`, and this change applies after it.
