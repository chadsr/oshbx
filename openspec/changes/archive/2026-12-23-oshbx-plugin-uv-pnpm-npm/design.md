# Design

## Context

See proposal.md for why.
What sets the approach:

- **What the model gives.**
  `oshbx-plugin-model` brings the three keys this change uses.
  `after_push FN ARGS` runs `oshbx_FN` in the sandbox where the hooks `push_clean` and `push_post` run,
  after the upload.
  When it fails, oshbx prints what the sandbox said, warns, and goes on.
  `cache DIR` saves a directory as `<sandbox>.state<DIR>.<platform>.tgz` when its hash changes.
  That happens at the end of a pull that started the sandbox.
  It puts the archive into each new sandbox of the same platform before its first session.
  `check_image CMD` runs `CMD --version` in the final image, with no network.
- **mise is the template.**
  Its `plugin.conf` and its `sandbox.sh`, with its tests and its page, show each of the three.
- **The shell of the sandbox.**
  `rsh` runs a non-login shell, so a tool is the binary of the layer under `/usr/local/bin`,
  without a shim that a profile puts on the PATH.
- **The base.**
  `alpine` holds `bash`, `git` and `ca-certificates`: no Python and no Node.js.
  Its XDG variables are unset and its `HOME` is `/sandbox`.
  A tool keeps to the XDG defaults under it.
- **The checkout.**
  `prepare` runs `git clean -qfd` at each push, and the pull leaves out what git in the sandbox ignores.
  For the same reason `prepare` writes the paths of `--with` into `.git/info/exclude` of the checkout.
- **Upstream.** uv 0.14.0 publishes a musl and a glibc build, for x86_64 and for aarch64.
  Its musl build is linked to musl, so unlike the static `mise` it runs on the alpine base alone.
  `pnpm@12.30.1` on npm names `@pnpm/exe.linux-x64`, `-x64-musl`, `-arm64` and `-arm64-musl` as optional dependencies.
- **Verified with uv 0.14.0 in a sandbox whose `HOME` is `/sandbox`:** `uv cache dir` prints `/sandbox/.cache/uv`,
  `uv python dir` prints `/sandbox/.local/share/uv/python`,
  and `uv python list --all-platforms` names managed Pythons for `linux-x86_64-musl`.
- **The layers that already bring Node.js**
  (`openspec`, `claude`, `codex`)
  pin `node:26.15.0-alpine` and `node:26.15.0-trixie-slim` by digest and take the one that runs on the base.
  `mise` copies one binary from an image pinned by digest.
  `codex` names its platform packages in a `package.json` and lets `npm ci` choose.
- **Renovate** pins and moves the image references of the Dockerfiles, in one group,
  and `integration/image/test_helper.bash` checks that each pinned image has `linux/arm64`.

## Goals / Non-Goals

**Goals:**

- An install from the lock, in the sandbox, on every driver, with no code on the host.
- A replacement sandbox that installs from a cache instead of the registry.
- A layer that runs on the alpine base and on a base with glibc.
- Each plugin as small as the one of mise, and a line changed with a drop-in and not with a copy.

**Non-Goals:**

- A session opened below the lockfile, and a repository with more than one lockfile.
- An install without a lockfile, and a lock that oshbx writes or updates.
- A venv or `node_modules` copied from the host.
- A cache shared between sandboxes, deduplication, or a cap on a cache.
- A Node of `.nvmrc`, `.node-version` or `engines`.
  Each plugin honors what its tool honors itself and parses nothing.
  The layers bring one Node, and a `use-node-version` of pnpm works as on the host (decision 8).
- An instruction line for the agent, and a variable for an install (open question 1).

## Decisions

### 1. `uv`, `pnpm` and `npm` as plugins that declare without running code on the host

Each of `plugins/uv`, `plugins/pnpm` and `plugins/npm` holds `plugin.conf`, `sandbox.sh`, `network.yaml`,
`image/` and `README.md`.
None has a `plugin.sh`, so each is trusted with oshbx and `oshbx plugins wants` shows all of it.
The conf of uv, with the others differing in their words alone:

```text
description The environment of a uv project, installed from its lockfile after each push
cache /sandbox/.cache/uv
cache /sandbox/.local/share/uv
after_push uv $TARGET
check_image uv
```

*Why not one plugin for the three:* the spec has one tool a plugin, and `wants` should show the rules of one tool.
A repository that uses pnpm has no reason to download from PyPI.

*Why not detect on the host in a `plugin.sh`:* that is code on the host, with a question of trust.
It would also let the host choose what the sandbox has.
In the sandbox the tool sees the checkout as it is.

### 2. The lock fixes the project, and the install runs in the directory of the session

```sh
oshbx_uv() {
  cd "$1" || return 1
  [ -f uv.lock ] || return 0
  command -v uv >/dev/null ||
    { echo "the sandbox has no uv, so the dependencies of the repository are not installed" >&2; return 1; }
  # prepare cleans what git doesn't ignore, and the pull brings back what it doesn't ignore either.
  grep -qxF /.venv .git/info/exclude 2>/dev/null || echo /.venv >>.git/info/exclude
  uv sync --locked && return 0
  echo "could not install the dependencies of the repository with uv; run 'uv sync' inside the sandbox" >&2
  return 1
}
```

pnpm looks for `pnpm-lock.yaml` and ignores `node_modules`,
then runs `pnpm install --frozen-lockfile`. npm does the same with `package-lock.json` and `npm ci`.
The messages give the tool and its command.

*Why the directory of the session and not the root of the repository:* each tool reads a lock above it in its own way.
`uv sync` in a member of a workspace syncs that member, pnpm installs the whole workspace, npm the package alone.
One rule for the three is the directory of the session, which is the rule of mise.
A session opened below the lockfile doesn't install and finds the install of the parent through the tool.
The page of each plugin says to open the session where the lockfile is.

*Why not rely on the ignore files of the host:* the install goes into the checkout,
and `prepare` cleans what git doesn't ignore.
A repository that ignores `.venv` in its `.gitignore` is fine without the line.
One that ignores it through a global file of the host loses the install at each push without the line.
The pull would bring it back.
The line is the idiom of `prepare`.
Each plugin has its own line, since the sandbox text of a plugin is self-contained.

*Why check for the tool first:* with `from=` or `template=` oshbx doesn't build a layer or run `check_image`.
The message then gives what is missing instead of a command that can't run.

### 3. Commands that read the lock and never write it

| Plugin | Command | What it refuses |
| --- | --- | --- |
| `uv` | `uv sync --locked` | A lock out of date |
| `pnpm` | `pnpm install --frozen-lockfile` | A lock out of date |
| `npm` | `npm ci` | A lock out of date, or no lock |

*Why not `uv sync --frozen`:* it installs without checking that the lock is current.
A stale lock then installs in silence.
*Why not a plain `install`:* it may write the lock, and the pull would bring a lock the user never wrote to the host.
A lock out of date makes the tool fail, which is the warning of decision 5, and leaves the tree as it was.

### 4. The scripts of the packages run

No command passes `--ignore-scripts`, so `preinstall`,
`postinstall` and `prepare` run as the tool runs them. pnpm 10 and later blocks the scripts of dependencies
unless the repository allowlists them.
The plugin leaves that as it is.
The scripts run in the sandbox, under the policy, as the agent does.
One that downloads from a host outside the rules of the plugin fails, and under npm that fails the whole install.
The way out is a `*.yaml` drop-in for the host (decision 8), or a `*.sh` drop-in that replaces the function.

### 5. A failure is the warning of the core

The function returns 1 after one line on stderr. oshbx prints that line with its own warning, and the push goes on.
The session starts without the dependencies, as it starts without the tools when mise fails.
For a wheel or a package that lacks the platform, the text is the error of the tool, which gives the tag.

### 6. Each cache is a `cache` line, one directory a tool and two for uv

| Plugin | `cache` | What it holds |
| --- | --- | --- |
| `uv` | `/sandbox/.cache/uv` | The wheels uv downloads and what it builds |
| `uv` | `/sandbox/.local/share/uv` | The Pythons uv manages |
| `pnpm` | `/sandbox/.local/share/pnpm` | The store of pnpm, and the versions of itself it downloads |
| `npm` | `/sandbox/.npm/_cacache` | What npm downloads |

The base has no Python, so the first `uv sync` makes uv manage one.
The second line of uv brings it back, and the rules of decision 8 let uv download it.
The platform is part of the name of the archive.
A cache saved on musl is never restored on a base with glibc.

*Why not `persist`:* a cache may be lost.
`persist` refuses a replacement and removes a sandbox when its copy fails.
*Why not a volume through `mount`:* it needs `allow_driver_config` and a driver plugin, so not `from=` or `template=`.
The name would be the plugin's, and every sandbox of a user would share one.
*Why not a proxy on the host:* something to run, to keep up and to reach from every driver.

*What it costs:* an archive per sandbox and per platform that no repository shares.
A save comes at the end of a session that changed the cache, about 16 seconds and 349 MB on the host per gigabyte.
An install with nothing to do must leave the cache as it was.
Then the hash of the model saves nothing, and a test of the gateway suite checks it for each plugin.

*Why `_cacache` and not all of `.npm`:* npm writes a log under `_logs` at each run.
All of `.npm` changes at every install and would be saved at the end of each session.
The line is the directory of what npm downloads, and the logs remain beside it, outside the cache.

### 7. The layers: one binary a libc, and Node.js for the two of JavaScript

- **uv** copies `uv` from an image of uv for the libc of the base, named by its version tag.
  It tries the musl image and then the glibc one, as the layer of `openspec` tries node.
  It fails with the base in the message.
  Renovate pins the digest of the index of each, so no task writes one by hand.
  The image suite builds the layer on both and refuses a digest whose index has no `linux/arm64`.
- **pnpm** is the way `codex` is: `package.json` names the four executables of pnpm, exactly,
  and `npm ci --ignore-scripts` runs in the alpine image of node and in the glibc one.
  The final stage copies the executable that runs to `/usr/local/bin/pnpm`, and `node` to `/usr/local/bin/node`.
- **npm** takes `node`, `npm` and `npx` from the two images of node.
  `node` is for the libc of the base, as `openspec` does.
  The files of npm come from one stage alone, since they are JavaScript.

*Why `node` at `/usr/local/bin/node` and not one of the plugin's own?*
The scripts of the packages and the session itself need `node` on the PATH of a non-login shell.
The consequence is in decision 8.

*Why the same two digests as `openspec`?*
In all, three layers write the same `/usr/local/bin/node`.
The layer last in name order overwrites the others.
With one digest, they are the same file.

*Why not `apk add`, as `github` does:* no version is pinned, and there is nothing for a base with glibc.

Renovate moves the four `@pnpm/exe.*` as one release, as it moves the variants of claude code and of codex.

### 8. Three fragments, bound to the binary that downloads

| Plugin | Hosts | Binary |
| --- | --- | --- |
| `uv` | `pypi.org`, `files.pythonhosted.org`, `github.com`, `*.githubusercontent.com` | `/usr/local/bin/uv` |
| `pnpm` | `registry.npmjs.org`, `nodejs.org` | `/usr/local/bin/pnpm` |
| `npm` | `registry.npmjs.org` | `/usr/local/bin/node` |

GitHub is there for uv because it downloads the Pythons it manages from the releases of python-build-standalone.
nodejs.org is there for pnpm because of `use-node-version`: a repository that pins a Node in its `pnpm-workspace.yaml`
makes pnpm fetch it, as on the host.
The tool does the reading, from its own config, as uv reads `.python-version`, and the plugin leaves that to it.
That Node serves `pnpm run` and `pnpm node`.
A bare `node` is the one of the layer.
The entries agree with those of mise, as its file asks: `github.com` and `nodejs.org` without `allow_encoded_slash`,
`registry.npmjs.org` with it.
A test of the gateway suite installs a repository with a `use-node-version` on the alpine base.
The host goes in only if that Node runs there.
The rule of npm is on `node`, which is the process npm downloads in, so every `node` process has it.
The README of npm says so.
A lockfile that names packages on another host needs a `*.yaml` drop-in; each README shows the way,
as the page of mise does.

### 9. What CI checks, so no task needs Docker by hand

- `integration/image/sandbox-image.bats`:
  the three tools run in the final image on the alpine base and on the `trixie-slim` image of node.
  `uv cache dir`, `uv python dir`, `pnpm store path`
  and `npm config get cache` print a path below a directory the conf caches.
- `integration/gateway/state.bats`: for each plugin,
  a real install in a sandbox and a later one that leaves the hash of each archive as it was.
  It also runs a replacement sandbox whose push saves nothing.
- `integration/gateway/push.bats`: a `use-node-version` of pnpm fetches a Node that runs on the base,
  below the directory the plugin caches.

## Risks / Trade-offs

- [A package with no wheel for musl fails the whole `uv sync` on alpine] → The error of uv names the platform tag.
  The page says that a base with glibc, through `base=`, is the way, and the layer runs on one.
- [`npm ci` writes `node_modules` again at each push] → From the cache, with no download.
  The test of the cache in the gateway suite fails if it downloads anything, since the pull then saves.
- [A cache saved at the end of a session costs time and disk] → Only when its hash changed.
  The README gives the archive and the file to remove.
  A failed save is a warning.
- [Every `node` process may reach the npm registry] → The plugin is opt-in, and its README says so.
- [The scripts of packages run in the sandbox] → Under the policy, as the agent is.
  One that needs another host fails, and a drop-in adds the host.
- [A cache grows with no cap] → A non-goal of the model.
  The README says how big it gets.
- [A tool that rewrites its cache at an install with nothing to do.] → It saves at each session. npm does,
  with a log at each run.
  Its line caches `_cacache` alone.
  The test of each cache in the gateway suite fails on any other, since the pull then saves.
- [The image of `from=` or `template=` may have no tool] → The warning names it.
  The layers aren't built there.
- [The Node of the layer ignores the repository] → Each plugin honors what its tool honors itself, and parses nothing.
  A `use-node-version` of pnpm fetches a Node, which a test of the gateway suite runs on the alpine base.
  Otherwise the pages say which Node the layer brings and which files are not read.
  An install refused under `engine-strict` names the version it wants.

## Open Questions

1. A variable for an install.
   Projects often need one, such as `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1` or `HUSKY=0`, and the conf has no `env` key.
   Until the model has one, the way is a `*.sh` drop-in that replaces the function.
   If `oshbx-plugin-model` or a change after it adds the key, the pages of the three name it.
   This change doesn't wait for it.
2. Whether the image of the VM driver carries the three tools.
   There the plugins are what decision 2 makes of a sandbox without a tool: a warning, and nothing installed.
   Each task is the same whatever the answer.
