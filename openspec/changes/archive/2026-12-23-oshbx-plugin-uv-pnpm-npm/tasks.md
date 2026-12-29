# Tasks

`oshbx-plugin-model` is archived: `after_push`,
`cache` and `check_image` run from a `plugin.conf`. mise is the template of each plugin,
and its cache has made the round trip through the gateway.
Each scenario of the delta gets a test named after it, except the ones that say what a README says.
`vale` reads the pages, and a test of their sentences breaks at each rewording.

- `tests/bundled-plugins.bats`: the scenarios of `The environment of a uv project`, of pnpm and of npm.
  The same file gets `The check` of the three layers and `A replacement sandbox` of the three caches,
  then `The hosts` of the three sets of network rules and `The install stays in the sandbox`
- `integration/image/sandbox-image.bats`: `A base with glibc` of the three layers
- `integration/gateway/state.bats`: `A replacement sandbox` of the three caches

Tasks end with a test or a command.
The unit tests and the lint run in a checkout without Docker and without a gateway.
Both integration suites need one, and CI runs them in its jobs Test (sandbox images) and Test (gateway).

## 1. `uv`

- [x] 1.1 `plugins/uv/plugin.conf` as decision 1 lists and `plugins/uv/sandbox.sh` with `oshbx_uv` of decision 2.
      `tests/bin/uv` is a copy of `tests/bin/mise` that logs each argument after `uv` and fails
      when `MOCK_UV_FAIL` is set.
      In `tests/bundled-plugins.bats`, add the tests of the four scenarios of `The environment of a uv project`,
      on the tests of mise.
      `The sandbox has no uv` uses `without_tool uv` and asserts that `uv` wasn't called.
      Verify: `hk check plugins/uv tests/bin/uv` passes,
      and `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 1.2 `plugins/uv/network.yaml` with the entry of decision 8, under the key `uv_packages`.
      In `tests/bundled-plugins.bats`, add `The network rules of uv (The hosts)`: with the plugin alone on,
      the policy lists each host of the file, its keys start with `uv_` and its `binaries` names `/usr/local/bin/uv`.
      Verify: `hk check plugins/uv/network.yaml` passes, and the test passes.
- [x] 1.3 `plugins/uv/image/Dockerfile`: `ARG BASE` and `FROM ${BASE}`.
      It uses the images of uv for its musl build and its glibc build, each named by its version tag.
      The executable that runs is copied to `/usr/local/bin/uv`.
      A failure gives the base in its message.
      Renovate pins the digest of the index of each (`docker:pinDigests`).
      The rest of the image is unchanged.
      In `tests/bundled-plugins.bats`, add `The uv layer (The check)`, on the test of mise.
      There, `docker run --rm --network none oshbx-sandbox uv --version` comes after the build of `oshbx-sandbox`.
      Verify: `hk check plugins/uv/image` passes, and the test passes.
      CI builds the layer on both bases in 4.1.
- [x] 1.4 `plugins/uv/README.md` by `The README of a bundled plugin`.
      It covers what it needs on the host (nothing) and in the sandbox
      (its layer, or `uv` in the image with `from=` or `template=`).
      It says what it declares and where the install goes.
      It also says that the session opens where the `uv.lock` is.
      A lock out of date is a warning and nothing is written, it says.
      The scripts of the packages run.
      The cache comes back on the same platform and is downloaded again on another one.
      The README says where the archive is, how big it gets and which file to remove to drop it.
      It also says that a package with no wheel for musl fails the install on alpine,
      and that a base with glibc is the way.
      The hosts the policy allows come last.
      It shows the drop-ins, as the page of mise does: `uv.d/10-reset.conf` with `network` alone,
      then `uv.d/20-mine.yaml` with entries whose keys start with `uv_`.
      `docs/src/plugins/uv.md` says the same,
      with its row in the table of `docs/src/plugins.md` and its line in `docs/src/SUMMARY.md`.
      In `tests/bundled-plugins.bats`, add `The cache of uv (A replacement sandbox)` on the test of the cache of mise.
      Verify: `vale plugins/uv docs/src/plugins/uv.md docs/src/plugins.md docs/src/SUMMARY.md` passes,
      `mdbook build docs` passes, and the test passes.

## 2. `pnpm`

- [x] 2.1 `plugins/pnpm/plugin.conf` and `plugins/pnpm/sandbox.sh` with `oshbx_pnpm`, which looks for `pnpm-lock.yaml`,
      ignores `node_modules` and runs `pnpm install --frozen-lockfile`.
      `tests/bin/pnpm` with `MOCK_PNPM_FAIL`.
      In `tests/bundled-plugins.bats`, add the tests of the four scenarios of `The environment of a pnpm project`.
      Verify: `hk check plugins/pnpm tests/bin/pnpm` passes,
      and `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 2.2 `plugins/pnpm/network.yaml`: the npm registry with `allow_encoded_slash` and `nodejs.org` without it,
      as the file of mise has both, under the key `pnpm_packages`, bound to `/usr/local/bin/pnpm`.
      In `tests/bundled-plugins.bats`, add `The network rules of pnpm (The hosts)`.
      Verify: `hk check plugins/pnpm/network.yaml` passes, and the test passes.
- [x] 2.3 `plugins/pnpm/image/`: a `package.json` that names `@pnpm/exe.linux-x64`, `-x64-musl`,
      `-arm64` and `-arm64-musl` at `12.30.1`, with its `package-lock.json`.
      The `Dockerfile` runs `npm ci --ignore-scripts` in the alpine image of node and in the trixie one.
      Then it copies the executable that runs to `/usr/local/bin/pnpm` and `node` to `/usr/local/bin/node`,
      as the layer of `openspec` takes node.
      `renovate.jsonc` moves the four `@pnpm/exe.*` as one release.
      In `tests/bundled-plugins.bats`, add `The pnpm layer (The check)`.
      Verify: `hk check plugins/pnpm/image renovate.jsonc` passes, and the test passes.
- [x] 2.4 `plugins/pnpm/README.md` and `docs/src/plugins/pnpm.md`, with the row and the line, as 1.4 does for uv.
      The README says that pnpm 10 and later blocks the scripts of dependencies unless the repository allowlists them.
      It also says that the layer brings Node.js at one version, `26.15.0`, and that `.nvmrc`,
      `.node-version` and `engines` are not read.
      It names `use-node-version` in `pnpm-workspace.yaml` as the way of pnpm itself. pnpm fetches that Node,
      and `pnpm run` uses it.
      A bare `node` is the one of the layer, which 4.3 tests.
      In `tests/bundled-plugins.bats`, add `The cache of pnpm (A replacement sandbox)`.
      Verify: `vale plugins/pnpm docs/src/plugins/pnpm.md docs/src/plugins.md docs/src/SUMMARY.md` passes,
      `mdbook build docs` passes, and the test passes.

## 3. `npm`

- [x] 3.1 `plugins/npm/plugin.conf` and `plugins/npm/sandbox.sh` with `oshbx_npm`, which looks for `package-lock.json`,
      ignores `node_modules` and runs `npm ci`.
      `tests/bin/npm` with `MOCK_NPM_FAIL`.
      In `tests/bundled-plugins.bats`, add the tests of the four scenarios of `The environment of an npm project`.
      Verify: `hk check plugins/npm tests/bin/npm` passes,
      and `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 3.2 `plugins/npm/network.yaml`: the npm registry with `allow_encoded_slash`, under the key `npm_packages`,
      bound to `/usr/local/bin/node`.
      In `tests/bundled-plugins.bats`, add `The network rules of npm (The hosts)`.
      Verify: `hk check plugins/npm/network.yaml` passes, and the test passes.
- [x] 3.3 `plugins/npm/image/Dockerfile`: `node`, `npm` and `npx` from the two images of node that `openspec` pins,
      `node` for the libc of the base and the files of npm from one stage.
      In `tests/bundled-plugins.bats`, add `The npm layer (The check)`.
      Verify: `hk check plugins/npm/image` passes, and the test passes.
- [x] 3.4 `plugins/npm/README.md` and `docs/src/plugins/npm.md`, with the row and the line, as 1.4 does for uv.
      The README says that `npm ci` writes `node_modules` again at each push, from the cache.
      It also says that every `node` process may reach the registry.
      The layer brings Node.js at one version, `26.15.0`, it says.
      Then it says that `.nvmrc`, `.node-version` and `engines` are not read.
      An install on another Node fails under `engine-strict`, naming the version npm wants, it says.
      In `tests/bundled-plugins.bats`, add `The cache of npm (A replacement sandbox)`.
      Verify: `vale plugins/npm docs/src/plugins/npm.md docs/src/plugins.md docs/src/SUMMARY.md` passes,
      `mdbook build docs` passes, and the test passes.
- [x] 3.5 In `tests/bundled-plugins.bats`, add `The install stays in the sandbox (A repository that doesn't ignore it)`,
      over the three plugins.
      The repository has its lockfile and no ignore for the directory of the install.
      A harness writes a file under that directory in the sandbox.
      After the push, `.git/info/exclude` of the sandbox's checkout lists the directory, the pull leaves the file out,
      and a second push keeps it.
      Verify: the test passes for each plugin.

## 4. CI and the spec

- [x] 4.1 `integration/image/sandbox-image.bats`: `uv`,
      `pnpm` and `npm` join the tools of `A layer builds on every base: the binary of each tool runs in the image`.
      Add `A base with glibc: the layers of uv, pnpm and npm build on an image with glibc`:
      each layer built with `BASE` set to the `trixie-slim` image of `openspec`,
      `<tool> --version` running there with no network, and the images gone after.
      Add that the tools keep to the cached directories: `uv cache dir`, `uv python dir`,
      `pnpm store path` and `npm config get cache` print a path below a directory the conf caches.
      Verify: the file passes where the driver builds, and fails before its first test where it can't.
      CI runs it in Test (sandbox images).
- [x] 4.2 `integration/gateway/test_helper.bash`: `uv`,
      `pnpm` and `npm` join the mocks that `real_tools` refuses first on PATH.
      `integration/gateway/state.bats` gets `The cache of uv (A replacement sandbox)`, and the same for pnpm and npm,
      on the tests of the cache of mise.
      Each has a repository whose lockfile names a package that has a build for musl.
      That is `pyproject.toml` with `uv.lock`,
      `package.json` with `pnpm-lock.yaml` or `package.json` with `package-lock.json`.
      The push installs it, and the pull saves each `cache` directory once.
      Once two pushes have installed, a third that has nothing to install saves nothing,
      the hash of each archive being as it was.
      A sandbox that replaces the first installs from the cache, since the pull after its push saves nothing.
      If a cache changes at an install with nothing to do, decision 6 in this task changes.
      Verify: the file passes where a gateway is registered and the driver runs,
      and fails before its first test where neither does.
      CI runs it in Test (gateway).
- [x] 4.3 `integration/gateway/push.bats`: `push: a use-node-version of pnpm fetches a Node that runs on the sandbox`.
      A repository whose `pnpm-workspace.yaml` holds `use-node-version` at a Node other than `26.15.0`
      and whose `pnpm-lock.yaml` names a package.
      After the push, `pnpm run` in the sandbox reports that Node and a bare `node` reports `v26.15.0`,
      with the Node below `/sandbox/.local/share/pnpm`.
      Should that Node not run on the base,
      `nodejs.org` goes from decision 8 and from the requirement *The network rules of pnpm*.
      It also goes from the fragment and from the README.
      Verify: the file passes where a gateway is registered and the driver runs,
      and fails before its first test where neither does.
      CI runs it in Test (gateway).
- [x] 4.4 In `openspec/specs/bundled-plugins/spec.md`, extend the Purpose by hand: `uv`,
      `pnpm` and `npm` install what a lockfile of a repository names.
      A delta ignores the Purpose of a capability that exists.
      Add to `.styles/config/vocabularies/oshbx/accept.txt` the words of the new pages that `vale` asks for.
      Verify: `hk check openspec/specs/bundled-plugins/spec.md` passes,
      and `vale docs/src/plugins plugins/uv plugins/pnpm plugins/npm` passes.

## 5. The whole

- [x] 5.1 The lint passes: `hk check --all`, with shellcheck on both sides,
      hadolint on the three Dockerfiles and `openshell policy lint` on the three fragments.
- [x] 5.2 The suite passes: `bats --recursive --print-output-on-failure tests`.
- [x] 5.3 The change validates: `openspec validate oshbx-plugin-uv-pnpm-npm --strict`.

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result: the delta is merged into `openspec/specs/bundled-plugins/spec.md`,
  and `openspec validate --all --strict` passes.
- Raise in `oshbx-plugin-model`, or in a change after it, an `env` key of the conf for a variable of an install
  (open question 1 of the design).
- Ask whoever runs the VM driver whether its image has the three tools (open question 2 of the design).
- A base with glibc that oshbx bundles, if packages with no wheel for musl bite: a change of its own.
