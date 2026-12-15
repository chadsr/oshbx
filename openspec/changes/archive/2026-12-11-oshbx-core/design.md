# Design

## Context

See proposal.md for why oshbx is being defined.
This document covers how to build it.

The repository holds a licence and a README.
Everything else is built by this change.

What oshbx sits on, and what that imposes:

- **OpenShell is the only way in and out of a sandbox.** oshbx uses the CLI for `sandbox create`, `start`, `stop`,
  `delete`, `exec`, `upload`, `download`, `list` and `get`, for `profile` and `provider`, and for `policy lint`.
  There is no other interface to the sandbox.
- **A policy is one file.**
  It has static fields (`filesystem_policy`, `landlock`, `process`) and two dynamic ones
  (`network_policies`, `network_middlewares`).
  `openshell policy lint` validates a file offline.
  Checked while writing this design: it passes a policy with the static half alone,
  and one with a `network_policies:` block appended.
- **Mounts are the driver's configuration.**
  They go in through `sandbox create --driver-config-json`,
  which the gateway refuses unless its configuration has `allow_driver_config = true`.
- **`/sandbox` is the sandbox's writable layer.**
  What the agent puts there is gone when the sandbox is deleted, except what a mounted volume holds.
- **The sandbox is hostile.**
  The agent controls everything the sandbox prints, every path it names,
  and the contents of the sync directory oshbx reads.
  Nothing from it reaches the host's git or its filesystem unchecked.
- **Two shells.** The host has bash and GNU tools.
  The sandbox has `/bin/sh`: busybox ash on Alpine, the base oshbx ships.

The requirements live in `specs/`.
This document does not restate them.

## Goals / Non-Goals

**Goals:**

- One implementation of the sync that no agent or plugin changes.
  An agent adds a directory, not a branch in the core.
- Every failure names its remedy.
  A user should never have to read the code to know what to do next.
- The work of the host is never lost, whatever the sandbox does.
- Each scenario of each spec is a test case.

**Non-Goals:**

- Isolating agents from each other inside a sandbox.
- Supporting hosts other than Linux with GNU tools.
- Merging YAML with a parser.
  The policy is assembled by concatenation.
- A generic plugin protocol across processes.
  Plugins share the shell of oshbx.

## Decisions

### 1. Repository layout and module map

```text
oshbx                       entry point: globals, helpers, locks, dispatch
lib/oshbx/lifecycle.sh      the image chain, volumes, create, start, stop, replace
lib/oshbx/sync.sh           push, the extra checkouts, discard
lib/oshbx/pull.sh           the pull and its recovery
lib/oshbx/setup.sh          the profiles and the providers
lib/oshbx/plugin.sh         the loader, the declarations, run_hook
lib/oshbx/diagnose.sh       the checks of the core
lib/oshbx/sandbox.sh        the sandbox side, POSIX sh
agents/<name>/              plugin.sh, image/, network.yaml, sandbox.sh, README.md
plugins/<name>/             the same shape
bases/<name>/              Dockerfile, policy.yaml (alpine is bundled)
examples/profiles/          a provider profile to copy
tests/<spec>.bats            one test file per specification: each scenario is a test case
tests/test_helper.bash      the setup and the assertions every test file shares
tests/bin/                  a mock per external tool
tests/real.sh               a run against the real gateway, by hand
```

The entry point finds `lib/` relative to itself, so the repository can be used from wherever it sits.

The host side is split by concern, and every file is sourced by the entry point:
all share one set of globals and helpers.
A hook needs the helpers (`rsh`, `up`, `work_dir`) and the state
(`TARGET`, `CHECKOUTS`), so a plugin has to see what the core sees.

`agents/`, `plugins/` and `bases/` mirror the configuration folder one to one.
What the repository ships under those names is what a user puts into `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/`.

### 2. The loader

One function loads both folders and validates as it goes:

```text
OSHBX_CFG/agents/*   and   OSHBX_CFG/plugins/*
  each entry must be a directory (a link is followed; one whose target is gone stops oshbx, named)
  its name must match ^[a-z][a-z0-9-]*$
  it must hold plugin.sh
  an agent whose name is a command name stops oshbx
  source plugin.sh with OSHBX_PLUGIN, OSHBX_PLUGIN_DIR and OSHBX_KIND (agent or plugin) set
  a sandbox.sh joins the text of every sandbox call
```

State the loader produces:

| Global | Holds |
| --- | --- |
| `OSHBX_AGENTS` | the names of the agents that are on, in name order |
| `OSHBX_PLUGINS` | the names of the plugins that are on, in name order |
| `OSHBX_AGENT_CMD` | an associative array: the agent's name and the words it runs |
| `OSHBX_MOUNTS`, `OSHBX_PERSIST` | the declarations, each an entry `volume directory mode` or `suffix directory` |
| `AGENT` | the agent chosen for a session, empty for every other command |

`oshbx_agent` writes into `OSHBX_AGENT_CMD` under the name of the agent calling it.
It refuses a plugin (`OSHBX_KIND` is `plugin`) and a second call from the same agent.

Hooks run over the concatenation of `OSHBX_AGENTS` and `OSHBX_PLUGINS`, so "name order" is one order over both,
with `pass` still last among the bundled ones by its name.
A plugin that answers for any credential must sort after those that name theirs: the rule is written for plugin writers,
and oshbx does not enforce it.

**Alternatives.**
A list file of names: two rules to load, one for a bundled plugin and one for a plugin of the user's own.
Links managed by oshbx: an installer, which is out of scope.

### 3. Dispatch

```text
$1 is a command                    that command
$1 names an agent that is on       a session of that agent; the rest is [dir]
otherwise                          a session of the default agent; $1 is [dir]
```

Commands are matched before anything is loaded, so `ls` and `halt` run with no configuration at all.
The agent word is matched after the loader ran.

The default agent: `agent=` from `config` when it names an agent that is on; else the only agent when exactly one is on;
else stop and list.

`config` is read with the same one-line lookup the state files use: `sed -n "s/^key=//p"`.
A key oshbx does not know stops it, because with two settings any other key is a misspelling.

**Alternatives.**
An `-a` flag: a second way to say what the bare word says, with a parsing question about where it goes.
An environment variable or a git setting: two more.

### 4. Locks

Three files per sandbox, all in the state folder and all taken with `flock`:

| Lock | File | Taken by | Held for |
| --- | --- | --- | --- |
| sync | `<sandbox>.sync.lock` | every command | the whole run. A session: while it starts and while it pulls at exit |
| session | `<sandbox>.<agent>.lock` | a session | its whole life. Taken under the sync lock |
| checkout | `<plugin>-<id>.lock` | the sync of an extra checkout | that sync |

Why files in the state folder: a lock left behind by a crash is harmless,
since `flock` is released when the process dies, and `$XDG_RUNTIME_DIR` is not always set.

Why there is no fourth lock for commands.
`push`, `stop`, `rebuild` and `discard` already hold the sync lock for their whole run,
which puts them in order against each other.
What they need from a session is to be told "a session runs", and the session locks say that.

**A checkout lock is no session lock.**
Two sandboxes may declare the same checkout, so the lock of one sync per plugin and id has no sandbox in its name.
A session lock has one, so its name holds a dot, which no plugin name and no checkout id may hold.
`session_runs` counts `<sandbox>.*.lock` alone, and never a checkout lock.

- `session_runs`: any `<sandbox>.*.lock` other than `sync.lock` that is held.
- `ls`, which holds nothing: an agent has a session when `<sandbox>.<agent>.lock` is held,
  for each directory of `OSHBX_CFG/agents`.
- `halt`: take the sync lock without waiting.
  Held: leave the sandbox alone.
  Free: `session_runs` decides, and the lock is held through the stop.

**A session.**

```text
probe <sandbox>.<agent>.lock   held: refuse at once, without waiting
wait for the sync lock (60 s)   then die, naming the lock
take <sandbox>.<agent>.lock     held: refuse at once
session_pre: the chosen agent, then the plugins
another session runs?
  no   bring the sandbox up to date (image, policy, sandbox), then push
  yes  pull; then check that nothing would be built or replaced; if it would, stop and name the session
close the sync lock
run the agent; keep its exit status
close the session lock
wait for the sync lock; pull; stop the sandbox unless a session runs
exit with the status of the agent
```

The session lock is released before the final pull on purpose.
A session of the same agent that starts during that pull waits on the sync lock,
and by the time it gets it the work is on the host.

**Why the session lock is taken under the sync lock.**
A session decides whether it joins by looking for other sessions' locks, and it looks while it holds the sync lock.
If a waiting session already held its own lock, two sessions that start together would both see one:
the first takes the second, still only waiting, for a running session, joins it and skips its push,
and so neither brings the sandbox up to date.
A session that waits holds nothing, so the first one still pushes.
The same agent is still refused without a wait: its lock is probed before the wait for the sync lock,
and taken again under it.

**Alternative.**
One lock per sandbox, held by a session and by the four commands alike.
It cannot tell "a session runs" from "a command runs" once two sessions share a sandbox,
and two agents cannot both hold it.

### 5. The image chain

Each stage is built on the tag of the stage before it:

```text
inputs  = hash over the stages in order, each its name and the hash of its files
label   = oshbx.inputs of the image oshbx-sandbox
rebuild, or label != inputs:
  base = oshbx-base:<hash of the files of the base>
  rebuild or base missing:  docker build [--no-cache] -t base  <stage of the base>
  tag = base
  for each layer:
    tmp = oshbx-tmp-<pid>-<n>
    docker build [--no-cache] --build-arg BASE=tag -t tmp  <stage of the layer>
    tag = tmp
  the last build carries --label oshbx.inputs=inputs
  with no layer, the base itself is built as oshbx-sandbox, with the label
  remove every tmp tag
  read USER from oshbx-sandbox: not a number, stop with the remedy
  docker run --rm --network none oshbx-sandbox git --version
  run_hook image_built
  a check that fails: docker image rm oshbx-sandbox, then stop
```

- **Staging.**
  The files of a stage are copied into the scratch directory first, links followed.
  The copy is the build context.
  A link whose target is gone is left out, as `cp -rL` would stop at it.
- **Hash of a stage.**
  The sorted `sha256sum` of its files, hashed again with the name of the stage.
  Twelve characters.
- **Tags, not image ids.** `FROM ${BASE}` wants a reference.
  A tag is the reference every builder accepts.
- **The base keeps its own tag.**
  An unchanged base is not built again when a layer changed.
- **The checks run once, on the final image.**
  Each agent and plugin checks there what it needs; the core checks `git` once for itself.

**Alternatives.**
One `Dockerfile` with a stage per agent and plugin: a new agent would be a change to that file,
and a user's own agent could not be added.
One image per combination of agents: two to the power of the number of layers.

### 6. The policy

```text
<base>/policy.yaml                    the static half, read_only written on one line
network_policies:
  <entries of agents/<name>/network.yaml, in name order>
  <entries of plugins/<name>/network.yaml, in name order>
```

Each target of a read-only mount is appended to `read_only`, once.

Checked before anything is built, each with the two files named: a `network_policies:` key in the base,
a key in two fragments, a `network_middlewares:` line in a fragment,
a `read_only` list that is not on one line when a read-only mount is declared.

Then `openshell policy lint` on the file, before `sandbox create`.

**Alternative.**
Merging the documents with a YAML tool: another dependency, comments and order lost,
and the lint would check the merge and not what oshbx wrote.

### 7. The sync protocol

The state file of a checkout, `<sandbox>.env` for the project and `<sandbox>.<plugin>-<id>.env` for an extra checkout:

| Field | Holds |
| --- | --- |
| `dir`, `target` | the host directory and the sandbox directory |
| `branch`, `host_head` | what was pushed |
| `base_tree` | the tree the sandbox reported at the push: the base of the next pull |

The file is written when the sandbox is created and is empty until the first push.
No file means oshbx does not know the sandbox.

**Push.**
Pull first when there is a state file, empty the state file, send the commits the sandbox lacks as a bundle,
make the checkout a copy of the branch, in the object format of the repository on the host
(SHA-1 or SHA-256: a bundle carries the ids of one form alone),
upload the working tree, remove what the plugins remove, let the plugins install,
then record the tree the sandbox reports.

The upload goes through a copy oshbx makes first, of what `git ls-files --cached --others --exclude-standard` names.
A submodule, and any other repository left inside the checkout, is a plain directory there,
without its `.git` at any depth.
On both sides such a directory is read by a git of its own, over a scratch git directory,
so the sandbox and the host select the same files: what it tracks, and what its own rules do not ignore.

**A synced directory cannot be moved.**
The checkout of the project and every extra checkout are volumes, mounted at their own path when the sandbox is created.
The kernel then refuses to rename or remove a mount point, while the files inside stay writable.
The paths stay where OpenShell's `sandbox download` and its editor need them, under the home.
The sandbox is annotated with the list, `oshbx-sync=<directories>`: mounts are fixed at creation,
so a synced directory missing from that annotation means the sandbox is replaced, after its pull, at the next start.
A directory that is no longer synced changes nothing.

**Alternative.**
A checkout under a parent owned by root, at a fixed name outside the home:
`openshell sandbox download` accepts a source under the sandbox's home only,
so the work could not be downloaded by hand.
Searching the sandbox for a checkout that moved: a heuristic, and the work is lost until it is found.

**Pull.**
The sandbox side writes `.oshbx-sync-out/`: a head line with the tree and the commit, the list of changes,
a pack of the objects the host lacks, and a bundle of the new commits.
The host then:

1. Starts the sandbox and checks that the checkout is there.
2. Downloads `.oshbx-sync-out` and checks it: plain files, a head line of two ids, a pack that indexes.
3. Refuses a commit that is not on top of the pushed one, unless `--force`.
4. Puts every version under a ref: `.host`, `.sandbox`, `.merged`.
5. Merges with `git merge-tree --write-tree --merge-base=<base_tree>`,
   the host's tree as ours and the sandbox's as theirs.
6. Protects: work of the host that the sandbox undid, `.gitignore` and `.gitattributes`, paths the host ignores,
   paths under a link.
7. Writes the result as a patch: every file copied aside, signals ignored, files put back when `git apply` stops.
8. Proves that every written path holds what the merge meant to write.
9. Fast-forwards the branch, or parks the commits under a ref.
   Records the conflicts.
10. Saves the state, then anchors the tree in the sandbox under `refs/oshbx-sync/base`.

Three invariants hold through all of it:

- Nothing is written to the working tree before every version is under a ref.
- The state file advances only after the files are written and checked.
  A pull that stops before leaves the work in the sandbox, offered again.
- A pull that stops after writing goes on from `refs/oshbx-sync/<sandbox>.host` at the next one,
  never from text it wrote itself.
  The conflicts file starts with `pulling=1` while that is so.

The sandbox's own refs, `refs/oshbx-sync/base` and `refs/oshbx-sync/next`,
keep the trees of the last sync and of the pull in flight reachable.
They only protect, so one that cannot be written is a warning.

### 8. Removals before installs

`push_clean` runs for every agent and plugin before any `push_post`.
The reason is a pair: OpenCode's cleanup deletes `/sandbox/.claude` and `/sandbox/CLAUDE.md`,
because its agent could have planted them.
Run in name order with a Claude Code agent that installs its configuration in `push_post`,
OpenCode would delete what Claude Code just installed.
Two phases fix that for any pair, whatever their names.

**Alternative.**
Run each agent's hooks in turn: the deletion lands on whichever agent sorts after.

### 9. Errors and hooks

- `die` prints `ERROR:` and the remedy, and exits 1.
  A remedy is a command wherever one exists.
- The entry point runs with `set -euo pipefail`.
  A hook that fails ends the command as inline code would, so no hook is called from an `if` or before `||`,
  where `set -e` is off.
- `secret` and `checkouts` are captured: they return a status, never call `die`, and run with `set -e` off,
  so they check their own steps.
- A sandbox step that fails fails its command.
  The step is named: `step: snap`, `step: head`, `step: pack`.

### 10. The trust boundary

| Comes from the sandbox | Control |
| --- | --- |
| stdout | through `clean`: tabs to spaces, control characters to `?`, whatever the locale |
| stderr | at most 2 MiB a step, through `ulimit -f`, then cleaned |
| the sync directory | nothing read that is not a plain file |
| the head line | two hexadecimal ids, or the step fails |
| the tree it reports | a tree id, or nothing goes into the state |
| a path in the tree | nothing under `.git`; nothing written through a link |
| git configuration of the checkout | hooks, fsmonitor and diff drivers disabled for oshbx's calls |
| the agent's index | never read or written: a scratch index |

### 11. Shebangs

| Runs in | Shebang or directive |
| --- | --- |
| host: `oshbx` | `#!/usr/bin/env bash` |
| host: `lib/oshbx/*.sh`, `plugin.sh` | `# shellcheck shell=bash` on line 1 |
| sandbox: `sandbox.sh` of the core and of plugins | `#!/bin/sh`, `# shellcheck shell=sh` |
| image: `RUN` lines and helper scripts | POSIX `sh` |
| tests: bats files and mocks | `#!/usr/bin/env bash` |

`env bash` takes the first bash on PATH, so a machine with an old system bash can provide a newer one.

**Alternative.**
POSIX sh on the host: a rewrite of the pull, which is the most delicate code in the tool.
It would not make oshbx run on BSD or macOS either, since the host side uses `stat -c`, `sed -z`,
`find -printf` and `xargs -r`.

### 12. Tooling and tests

- **Tools.** mise pins the development tools: biome, editorconfig-checker, hadolint, hk, jactionlint, jq, pkl, rumdl,
  shellcheck, shellharden, shfmt, taplo, typos, yamlfmt, zizmor.
  A second configuration adds the `openshell` CLI where only the policy lint needs it.
  Lock files are generated in this repository.
- **Lint.** hk runs the steps above, the `check-*` steps, and the policy lint: each base's `policy.yaml` as it is,
  each `network.yaml` wrapped in `version: 1` and `network_policies:`.
  Hadolint's shellcheck pass reads `RUN` lines as `sh`, so a bashism in a layer fails the lint.
- **Tests.** bats, with bats-support, bats-assert and bats-file, one file per specification and named after it.
  Every external tool is a mock in `tests/bin` that stands first on PATH and logs its calls.
  The mock of the OpenShell CLI keeps a filesystem of its own for the sandbox's checkout,
  and markers for sandboxes and providers.
  The helper points `HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` and `TMPDIR` into the test's folder,
  and offers a way to put a bundled agent, plugin or base into the test's configuration folder,
  and to write a stub agent that registers a command of the test's choice.
  A test writes into that folder to turn a thing on or off; no copy of the tree is made.
- **By hand.**
  `tests/real.sh` runs oshbx against the real gateway and Docker on a scratch repository,
  with one agent and then with a second joining.

## Risks / Trade-offs

- [Two agents in one sandbox share an image, a policy and a HOME, and are not isolated] → Stated in the README.
  A sandbox per agent with a shared volume is left out:
  it depends on OpenShell attaching one volume to two running sandboxes, which is unverified.
- [Two sessions in one sandbox depends on two concurrent `openshell sandbox exec` calls in one sandbox] → The group
  that builds sessions side by side starts with the two-agent `tests/real.sh` against the real gateway.
- [`oshbx-sandbox` is one tag for the machine] → Turning an agent or a plugin with a layer on or off rebuilds the image
  for every repository.
  Accepted: the enabled set rarely changes.
- [A synced directory is the mount point of a volume] → An upload into it
  and a download from it were tried on the real gateway, and `tests/real.sh` tries them again.
  The agent can still delete the files inside: a pull brings the deletions back.
- [A joining session does not push] → Edits made on the host reach the sandbox at the next start that pushes.
  Stated in the README.
- [The core reads OpenShell's error text to tell a missing sandbox from an unreadable one] → A change of wording would
  make every missing sandbox unreadable.
  The mock keeps the text, and `tests/real.sh` runs the real one.
- [A layer built for one libc fails on a base it was not built for] → `tests/image.sh` runs for the bundled base,
  and a layer fails naming its base.
- [A checkout in another object format than the repository on the host holds nothing
  that repository can read] → The pull refuses and names `oshbx discard`.
  A push past an empty state makes the checkout anew.
- [Concatenated YAML can produce a file that parses and is wrong] → The lint runs before every create,
  and a duplicate key stops before it.
- [The host side needs bash 4.4 and GNU tools] → Stated in the README as the requirement.
- [The plugin API is a shared shell] → The naming rule, `set -euo pipefail`, and a test for every hook.
  No isolation, by design, and stated.

## Open Questions

- Claude Code: how to install its binary on each base, in particular on musl;
  where it keeps its configuration and its state; which endpoints it needs.
  Taken from its documentation when its agent is built.
  The spec fixes the shape, not these details.
- Whether OpenCode reads `/etc/opencode/opencode.jsonc` when no `.json` is generated beside it.
  Its `image_built` check answers it on the first build.
- `openshell policy lint` on a fully assembled policy, with every fragment of the bundled agents and plugins.
  The two shapes were checked, static alone and static with one rule.
