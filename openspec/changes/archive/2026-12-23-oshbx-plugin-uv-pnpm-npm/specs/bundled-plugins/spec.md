# Spec Delta

## ADDED Requirements

### Requirement: The environment of a uv project

The uv plugin SHALL hold `after_push uv $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `uv.lock`, each push SHALL run `uv sync --locked` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `uv.lock` and a push runs
- **THEN** `uv sync --locked` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `uv.lock`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** uv can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `uv sync` inside the sandbox, and the push goes on

#### Scenario: The sandbox has no uv

- **WHEN** the checkout the session opens has a `uv.lock` and the sandbox has no `uv`
- **THEN** oshbx warns that the sandbox has no `uv`, and the push goes on

### Requirement: The environment of a pnpm project

The pnpm plugin SHALL hold `after_push pnpm $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `pnpm-lock.yaml`,
each push SHALL run `pnpm install --frozen-lockfile` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `pnpm-lock.yaml` and a push runs
- **THEN** `pnpm install --frozen-lockfile` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `pnpm-lock.yaml`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** pnpm can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `pnpm install` inside the sandbox,
  and the push goes on

#### Scenario: The sandbox has no pnpm

- **WHEN** the checkout the session opens has a `pnpm-lock.yaml` and the sandbox has no `pnpm`
- **THEN** oshbx warns that the sandbox has no `pnpm`, and the push goes on

### Requirement: The environment of an npm project

The npm plugin SHALL hold `after_push npm $TARGET` in its `plugin.conf`.
When the checkout the session opens has a `package-lock.json`, each push SHALL run `npm ci` in the sandbox.
That installs from the lock and leaves the lock and the project as they are.
Without one nothing of the kind SHALL run.
A failure SHALL be a warning: the session starts without the dependencies.

#### Scenario: A repository with a lock

- **WHEN** the checkout the session opens has a `package-lock.json` and a push runs
- **THEN** `npm ci` ran in the sandbox, after the upload

#### Scenario: No lock

- **WHEN** the checkout the session opens has no `package-lock.json`
- **THEN** nothing of the kind runs

#### Scenario: It fails

- **WHEN** npm can't install the dependencies
- **THEN** oshbx warns with what the sandbox said, which says to run `npm ci` inside the sandbox, and the push goes on

#### Scenario: The sandbox has no npm

- **WHEN** the checkout the session opens has a `package-lock.json` and the sandbox has no `npm`
- **THEN** oshbx warns that the sandbox has no `npm`, and the push goes on

### Requirement: The uv layer

The uv plugin SHALL bring a layer with `uv` at `/usr/local/bin/uv`, built for the libc of the base,
and hold `check_image uv` in its `plugin.conf`, which runs `uv --version` in the final image.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `uv --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `uv --version` runs there

### Requirement: The pnpm layer

The pnpm plugin SHALL bring a layer with `pnpm` at `/usr/local/bin/pnpm` and Node.js at `/usr/local/bin/node`,
built for the libc of the base.
It SHALL also hold `check_image pnpm` in its `plugin.conf`, which runs `pnpm --version` in the final image.
Its README SHALL name the Node the layer brings.
It SHALL say that `.nvmrc`, `.node-version` and `engines` are not read,
and name `use-node-version` as the way of pnpm itself.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `pnpm --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `pnpm --version` and `node --version` run there

#### Scenario: The README

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it says which Node the layer brings, that `.nvmrc`, `.node-version` and `engines` are not read,
  and that a `use-node-version` of the repository makes pnpm fetch a Node

### Requirement: The npm layer

The npm plugin SHALL bring a layer with Node.js at `/usr/local/bin/node` and `npm` at `/usr/local/bin/npm`,
built for the libc of the base.
It SHALL also hold `check_image npm` in its `plugin.conf`, which runs `npm --version` in the final image.
Its README SHALL name the Node the layer brings.
It SHALL say that `.nvmrc`, `.node-version` and `engines` are not read.
It SHALL also say that an install on another Node fails under `engine-strict`.

#### Scenario: The check

- **WHEN** oshbx builds the final image on the alpine base with the plugin on
- **THEN** `npm --version` ran in it, with no network

#### Scenario: A base with glibc

- **WHEN** someone builds the layer on a base with glibc
- **THEN** `npm --version` and `node --version` run there

#### Scenario: The README

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says which Node the layer brings, that `.nvmrc`, `.node-version` and `engines` are not read,
  and that an install on another Node fails under `engine-strict`

### Requirement: The cache of uv

The uv plugin SHALL hold `cache /sandbox/.cache/uv` and `cache /sandbox/.local/share/uv` in its `plugin.conf`,
which are where uv keeps what it downloads, the Pythons it manages among them.
A sandbox it replaces SHALL start with the contents of the caches when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the caches, and the push installs from them

#### Scenario: The README

- **WHEN** someone reads the README of the uv plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It also says where the archive is, how big it gets and which file to remove

### Requirement: The cache of pnpm

The pnpm plugin SHALL hold `cache /sandbox/.local/share/pnpm` in its `plugin.conf`,
which is where pnpm keeps its store and the versions of itself it downloads.
A sandbox it replaces SHALL start with the contents of the cache when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the cache, and the push installs from it

#### Scenario: The README

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It also says where the archive is, how big it gets and which file to remove

### Requirement: The cache of npm

The npm plugin SHALL hold `cache /sandbox/.npm/_cacache` in its `plugin.conf`,
which is where npm keeps what it downloads.
The logs npm writes at each run SHALL stay outside it, so that an install with nothing to do leaves the cache as it was.
A sandbox it replaces SHALL start with the contents of the cache when the platform is the same,
and download again otherwise.
Its README SHALL say so, and say where the archive is, how big it gets and which file to remove to drop it.

#### Scenario: A replacement sandbox

- **WHEN** a session installed the dependencies and oshbx replaces the sandbox on the same platform
- **THEN** the new sandbox starts with the cache, and the push installs from it

#### Scenario: The README

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says that the cache comes back on the same platform and is downloaded again on another one.
  It also says where the archive is, how big it gets and which file to remove

### Requirement: The network rules of uv

The `network.yaml` of the uv plugin SHALL hold the hosts of PyPI and of GitHub, for the Pythons uv manages.
Its keys start with `uv_` and are bound to `/usr/local/bin/uv`.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say how to add a host or drop the rules that come with the plugin, using a drop-in.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the uv plugin
- **THEN** it names `uv.d/` and shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host.
  It says that a drop-in adds its rules after the ones that come with the plugin

### Requirement: The network rules of pnpm

The `network.yaml` of the pnpm plugin SHALL hold the npm registry and `nodejs.org`,
for the Node that a `use-node-version` of the repository names.
Its keys start with `pnpm_` and are bound to `/usr/local/bin/pnpm`.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say how to add a host or drop the rules that come with the plugin, using a drop-in.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the pnpm plugin
- **THEN** it names `pnpm.d/` and shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host.
  It says that a drop-in adds its rules after the ones that come with the plugin

### Requirement: The network rules of npm

The `network.yaml` of the npm plugin SHALL hold the npm registry,
with keys that start with `npm_` and bound to `/usr/local/bin/node`, which is the process npm downloads in.
They SHALL join the policy of every sandbox made with the plugin on.
Its README SHALL say that every `node` process has the rule,
and how to add a host or drop the rules that come with the plugin.

#### Scenario: The hosts

- **WHEN** a session starts with the plugin on and no other plugin
- **THEN** the policy of the sandbox has every host of its `network.yaml`

#### Scenario: The page says so

- **WHEN** someone reads the README of the npm plugin
- **THEN** it says that every `node` process has the rule and names `npm.d/`,
  and it shows `10-reset.conf` with `network` alone and a `*.yaml` drop-in that adds a host

### Requirement: The install stays in the sandbox

uv, pnpm and npm SHALL write what they install into the checkout: `.venv`, `node_modules` and `node_modules`.
Git in the sandbox SHALL ignore that directory from then on, whether or not the repository ignores it.
A pull SHALL NOT bring it to the host, and a later push SHALL NOT remove it.

#### Scenario: A repository that doesn't ignore it

- **WHEN** the checkout the session opens has a lockfile, its repository has no ignore for the directory of the install,
  and a push runs
- **THEN** git in the sandbox ignores the directory, a pull leaves it out and the next push keeps it
