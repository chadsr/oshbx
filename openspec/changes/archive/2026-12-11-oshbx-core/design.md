# Design

## Context

See proposal.md for the reason behind oshbx.
This document covers how to build it.

The repository contains a licence and a README.
This change builds everything else.

What oshbx sits on, and what that imposes:

- **OpenShell alone is the way in and out of a sandbox.** oshbx uses the `openshell` command for `sandbox create`,
  `start`, `stop`, `delete`, `exec`, `upload`, `download`, `list` and `get`, for `profile` and `provider`,
  and for `policy lint`.
  The sandbox has no other interface.
- **A policy is one file.**
  It has static fields (`filesystem_policy`, `landlock`, `process`) and two that oshbx fills in
  (`network_policies`, `network_middlewares`).
  `openshell policy lint` validates a file offline.
  Checked while writing this design: it passes a policy with the static half alone,
  and one with a `network_policies:` block appended.
- **Mounts are the driver's configuration.**
  They go in through `sandbox create --driver-config-json`,
  which the gateway refuses unless its configuration has `allow_driver_config = true`.
- **`/sandbox` is the sandbox's writable layer.**
  Files the agent puts there disappear together with the sandbox.
  The files in a mounted volume remain.
- **The sandbox is hostile.**
  The agent controls everything the sandbox prints, every path it names,
  and the contents of the sync directory oshbx reads. oshbx checks everything from it before it goes into the host's git
  or its filesystem.
- **Two shells.** The host has bash and GNU tools.
  The sandbox has `/bin/sh`: busybox ash on Alpine, the base oshbx bundles.

The requirements live in `specs/`.
This document describes the build instead.

## Goals / non-goals

**Goals:**

- One sync that every agent and plugin uses unchanged.
  An agent adds a directory.
  It leaves the core alone.
- Each failure comes with its remedy.
  A user should never have to read the code to know what to do next.
- The work of the host is never lost, whatever the sandbox does.
- Each scenario of each spec is a test case.

**Non-Goals:**

- Isolating agents from each other inside a sandbox.
- Supporting hosts other than Linux with GNU tools.
- Merging YAML with a parser.
  Concatenation assembles the policy.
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

The entry point finds `lib/` relative to itself.
The repository works from wherever it sits.

The host side splits by concern, and the entry point sources every file: all share one set of globals and helpers.
A hook needs the helpers (`rsh`, `up`, `work_dir`) and the state
(`TARGET`, `CHECKOUTS`), so a plugin has to see what the core sees.

`agents/`, `plugins/` and `bases/` mirror the configuration folder one to one.
What the repository bundles under those names is what a user puts into `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/`.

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

Hooks run over the concatenation of `OSHBX_AGENTS` and `OSHBX_PLUGINS`, so “name order” is one order over both,
with `pass` still last among the bundled ones by its name.
A plugin that answers for any credential must sort after those that name theirs: the rule aims at plugin writers,
and oshbx doesn't enforce it.

**Alternatives.**
A list file of names would mean two rules to load, one for a bundled plugin and one for a plugin of the user's own.
Links managed by oshbx: an installer, which is out of scope.

### 3. Dispatch

```text
$1 is a command                    that command
$1 names an agent that is on       a session of that agent; the rest is [dir]
otherwise                          a session of the default agent; $1 is [dir]
```

oshbx matches commands before it loads anything,
so `ls` and `halt` run without a configuration file. oshbx matches the agent word after the loader ran.

The default agent is the `agent=` value of `config` when an agent that is on has that name.
Without that value, the default is the one agent on when one agent alone is on.
Otherwise oshbx stops and lists the agents.

oshbx reads `config` with the same one-line lookup the state files use: `sed -n "s/^key=//p"`.
A key oshbx doesn't know stops it, because with two settings any other key is a misspelling.

**Alternatives.**
An `-a` flag: a second way to say what the bare word says, with a parsing question about where it goes.
An environment variable or a git setting: two more.

### 4. Locks

Each sandbox has its lock files in the state folder, and oshbx takes each with `flock`:

| Lock | File | Taken by | Held for |
| --- | --- | --- | --- |
| sync | `<sandbox>.sync.lock` | every command | the whole run. For a session, while it starts and while it pulls at exit |
| session | `<sandbox>.<agent>.lock` | a session | its whole life. Taken under the sync lock |
| checkout | `<plugin>-<id>.lock` | the sync of an extra checkout | that sync |

The lock files are in the state folder.
A lock that a crash leaves behind is harmless, because the kernel drops a `flock` lock when the process ends.
A lock in `$XDG_RUNTIME_DIR` would need that variable, which isn't always set.

Why there is no fourth lock for commands.
`push`, `stop`, `rebuild` and `discard` already hold the sync lock for their whole run,
which puts them in order against each other.
They need to see “a session runs,” and the session locks say that.

**A checkout lock is no session lock.** Sandboxes may share a checkout.
The lock of one sync per plugin and id has no sandbox in its name because of that.
A session lock has one.
Its name contains a dot, and plugin names and checkout ids have no dot.
`session_runs` counts `<sandbox>.*.lock` alone, and never a checkout lock.

- `session_runs`: any `<sandbox>.*.lock` other than `sync.lock` with a `flock` on it.
- `ls`, without a lock: an agent has a session when a process holds `<sandbox>.<agent>.lock`,
  for each directory of `OSHBX_CFG/agents`.
- `halt`: take the sync lock without waiting.
  Held: leave the sandbox alone.
  Free: `session_runs` decides, and `halt` holds the lock through the stop.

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

oshbx releases the session lock before the final pull on purpose.
A session of the same agent that starts during that pull waits on the sync lock,
and by the time it gets it the work is on the host.

**Taking the session lock under the sync lock.**
A session finds the other sessions' locks while it holds the sync lock, and it joins when it finds one.
If a waiting session already held its own lock, two sessions that start together would both see one.
The first would take the second for a running session while the second still waits.
It would join that one and skip its push, and so neither would bring the sandbox up to date.
A session that waits has no lock, and the first session still pushes. oshbx still refuses the same agent without a wait:
it probes the lock before the wait for the sync lock and takes it again under it.

**Alternative.**
One lock per sandbox, held by a session, and by the four commands alike.
It can't tell “a session runs” from “a command runs” once two sessions share a sandbox,
and two agents can't both hold it.

### 5. The image chain

oshbx builds each stage on the tag of the stage before it:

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

- **Staging.** oshbx copies the files of a stage into the scratch directory first, links followed.
  The copy is the build context. oshbx leaves out a link whose target no longer exists, as `cp -rL` would stop at it.
- **Hash of a stage.**
  The sorted `sha256sum` of its files, hashed again with the name of the stage.
  Twelve characters.
- **Tags, not image ids.** `FROM ${BASE}` wants a reference.
  A tag is the reference every builder accepts.
- **The base has a tag of its own.**
  An unchanged base isn't built again when a layer changed.
- **The checks run once, on the final image.**
  Each agent and plugin checks there what it needs.
  The core checks `git` once for itself.

**Alternatives.**
One `Dockerfile` with a stage per agent and plugin: a new agent would be a change to that file,
and a user couldn't add an agent of their own.
One image per combination of agents: two to the power of the number of layers.

### 6. The policy

```text
<base>/policy.yaml                    the static half, read_only written on one line
network_policies:
  <entries of agents/<name>/network.yaml, in name order>
  <entries of plugins/<name>/network.yaml, in name order>
```

oshbx appends the target of each readonly mount to `read_only`, once.

Before oshbx builds anything, it checks for a `network_policies:` key in the base and for the same key in two fragments.
Each message gives the two files.
It also checks for a `network_middlewares:` line in a fragment and for a `read_only` list that spans lines
when a mount declares readonly.

Then `openshell policy lint` on the file, before `sandbox create`.

**Alternative.**
A YAML tool for the merge would add a dependency.
It would lose comments and order, and the lint would then check the merge instead of what oshbx wrote.

### 7. The sync protocol

The state file of a checkout, `<sandbox>.env` for the project and `<sandbox>.<plugin>-<id>.env` for an extra checkout:

| Field | Holds |
| --- | --- |
| `dir`, `target` | the host directory and the sandbox directory |
| `branch`, `host_head` | what the last push sent |
| `base_tree` | the tree the sandbox reported at the push: the base of the next pull |

oshbx writes the file when it creates the sandbox, and the file remains empty until the first push.
When the file is missing, oshbx doesn't know the sandbox.

**Push.**
Pull first when there is a state file, empty the state file, send the commits the sandbox lacks as a bundle,
make the checkout a copy of the branch, in the object format of the repository on the host
(SHA-1 or SHA-256, because a bundle has the ids of one form alone),
upload the working tree, remove what the plugins remove, let the plugins install,
then record the tree the sandbox reports.

The upload goes through a copy oshbx makes first, of what `git ls-files --cached --others --exclude-standard` names.
A submodule, and any other repository left inside the checkout, is a plain directory there,
without its `.git` at any depth.
On both sides a git of its own reads such a directory, over a scratch git directory,
so the sandbox and the host select the same files: what it tracks, and what its own rules don't ignore.

**A synced directory cannot move.**
The checkout of the project and every extra checkout are volumes,
and OpenShell mounts them at their own path when it creates the sandbox.
The kernel then refuses to rename or remove a mount point, while the files inside remain writable.
The paths stay where OpenShell's `sandbox download` and its editor need them,
under the home. oshbx annotates the sandbox with the list, `oshbx-sync=<directories>`,
because mounts don't change after creation.
A synced directory missing from that annotation means that oshbx replaces the sandbox, after its pull,
at the next start. oshbx doesn't change anything for a directory that is no longer synced.

**Alternative.**
A checkout under a parent owned by root, at a fixed name outside the home:
`openshell sandbox download` accepts a source under the sandbox's home and nowhere else,
so the user couldn't download the work by hand.
Searching the sandbox for a checkout that moved: a heuristic, and the work remains missing until the search finds it.

**Pull.**
The sandbox side writes `.oshbx-sync-out/` with a head line (the tree and the commit) and with the list of changes.
The directory also has a pack of the objects the host lacks and a bundle of the new commits.
The host then:

1. Starts the sandbox and checks that the checkout is there.
2. Downloads `.oshbx-sync-out` and checks that the files are plain,
   that the head line has two ids and that the pack indexes.
3. Refuses a commit that is not on top of the pushed one, unless `--force`.
4. Puts every version under a ref: `.host`, `.sandbox`, `.merged`.
5. Merges with `git merge-tree --write-tree --merge-base=<base_tree>`,
   the host's tree as branch one and the sandbox's as branch two.
6. Protects: work of the host that the sandbox undid, `.gitignore` and `.gitattributes`, paths the host ignores,
   paths under a link.
7. Writes the result as a patch, with every file copied aside first and signals ignored.
   It puts files back when `git apply` stops.
8. Proves that every written path contains what the merge meant to write.
9. Fast-forwards the branch, or parks the commits under a ref.
   Records the conflicts.
10. Saves the state, then anchors the tree in the sandbox under `refs/oshbx-sync/base`.

These invariants hold from start to end:

- oshbx doesn't write to the working tree before every version is under a ref.
- The state file advances once oshbx has written and checked the files.
  A pull that stops before leaves the work in the sandbox, offered again.
- A pull that stops after writing goes on from `refs/oshbx-sync/<sandbox>.host` at the next one,
  never from text it wrote itself.
  The conflicts file starts with `pulling=1` while that is so.

The sandbox's own refs, `refs/oshbx-sync/base` and `refs/oshbx-sync/next`,
keep the trees of the last sync and of the pull in flight reachable.
They protect and do nothing else.
A ref that oshbx can't write gives a warning.

### 8. Removals before installs

`push_clean` runs for every agent and plugin before any `push_post`.
OpenCode against Claude Code is the pair that shows the reason.
The cleanup of OpenCode deletes `/sandbox/.claude` and `/sandbox/CLAUDE.md`, because its agent could have planted them.
Run in name order with a Claude Code agent that installs its configuration in `push_post`,
OpenCode would delete what Claude Code installed in its `push_post`.
Separate phases fix that for any pair, whatever their names.

**Alternative.**
Run each agent's hooks one after the other: whichever agent sorts after loses what it installed.

### 9. Errors and hooks

- `die` prints `ERROR:` and the remedy, and exits 1.
  A remedy is a command wherever one exists.
- The entry point runs with `set -euo pipefail`.
  A hook that fails ends the command as inline code would, so oshbx never calls a hook from an `if` or before `||`,
  where `set -e` is off.
- oshbx captures the output of `secret` and `checkouts`: they return a status and never call `die`.
  They run with `set -e` off and check their own steps.
- A failed sandbox step makes the command fail.
  The message gives the step, as in `step: snap`, `step: head` and `step: pack`.

### 10. The trust boundary

| Comes from the sandbox | Control |
| --- | --- |
| stdout | through `clean`: tabs to spaces and control characters to `?`, whatever the locale |
| stderr | at most 2 MiB a step, through `ulimit -f`, then cleaned |
| the sync directory | nothing read that is not a plain file |
| the head line | two hexadecimal ids, or the step fails |
| the tree it reports | a tree id, or nothing goes into the state |
| a path in the tree | nothing under `.git`; nothing written through a link |
| git configuration of the checkout | hooks, fsmonitor and diff drivers turned off for oshbx's calls |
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
  A second configuration adds the `openshell` command
  for the policy lint alone. mise generates the lock files in this repository.
- **Lint.** hk runs the preceding steps, the `check-*` steps, and the policy lint: each base's `policy.yaml` unchanged,
  each `network.yaml` wrapped in `version: 1` and `network_policies:`.
  Hadolint's shellcheck pass reads `RUN` lines as `sh`, so a bashism in a layer fails the lint.
- **Tests.** bats, with bats-support, bats-assert and bats-file, one file per specification, and named after it.
  Every external tool is a mock in `tests/bin` that stands first on PATH and logs its calls.
  The mock of the `openshell` command keeps a filesystem of its own for the sandbox's checkout,
  and markers for sandboxes and providers.
  The helper points `HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` and `TMPDIR` into the test's folder,
and gives a way to put a bundled agent, a plugin or a base into the test's configuration folder.
  It also gives a way to write a stub agent that registers a command of the test's choice.
  A test writes into that folder to turn a thing on or off, without a copy of the tree.
- **By hand.**
  `tests/real.sh` runs oshbx against the real gateway and Docker on a scratch repository, with one agent,
  and then with a second joining.

## Risks / trade-offs

- [Agents in one sandbox share an image, a policy, and a HOME, and aren't isolated] → Stated in the README.
  The design leaves out a sandbox per agent with a shared volume:
  it depends on OpenShell attaching one volume to two running sandboxes, which nobody has verified.
- [Sessions in one sandbox depend on two concurrent `openshell sandbox exec` calls in one sandbox] → The group
  that builds sessions side by side starts with the two-agent `tests/real.sh` against the real gateway.
- [`oshbx-sandbox` is one tag for the machine] → Turning an agent or a plugin with a layer on or off rebuilds the image
  for every repository.
  Accepted: the enabled set is stable in practice.
- [A synced directory is the mount point of a volume] → An upload into it
  and a download from it have run on the real gateway, and `tests/real.sh` tries them again.
  The agent can still delete the files inside.
  A pull brings the deletions back.
- [A joining session doesn't push] → Edits made on the host come to the sandbox at the next start that pushes.
  Stated in the README.
- [The core reads OpenShell's error text to tell a missing sandbox from an unreadable one] → A change of wording would
  make every missing sandbox unreadable.
  The mock keeps the text, and `tests/real.sh` runs the real one.
- [A layer built for one libc fails on a base it wasn't built for] → `tests/image.sh` runs for the bundled base,
  and a layer that fails prints its base.
- [A checkout in another object format than the repository on the host is unreadable to
  that repository] → The pull refuses and names `oshbx discard`.
  A push past an empty state makes the checkout anew.
- [Concatenated YAML can produce a file that parses and is wrong] → The lint runs before every create,
  and a duplicate key stops before it.
- [The host side needs bash 4.4 and GNU tools] → Stated in the README.
- [The plugin API is a shared shell] → The naming rule, `set -euo pipefail`, and a test for every hook.
  No isolation, by design, and stated.

## Open questions

- Claude Code: how to install its binary on each base (musl before the others).
  The open questions are where it keeps its configuration and its state, and which endpoints it needs.
  The details come from its documentation when oshbx builds the agent.
  The spec fixes the form and leaves these details open.
- Whether OpenCode reads `/etc/opencode/opencode.jsonc` when a `.json` file is missing beside it.
  Its `image_built` check answers it on the first build.
- `openshell policy lint` on a fully assembled policy, with every fragment of the bundled agents and plugins.
  Static alone and static with one rule have both passed.
