# The reference of oshbx

The [README](../README.md) says what oshbx does and how to start with it.
This page holds the detail.

- [The configuration folder](#the-configuration-folder)
- [Sessions](#sessions)
- [How a push works](#how-a-push-works)
- [How a pull works](#how-a-pull-works): [conflicts](#conflicts), [the state folder](#the-state-folder),
  [the refs of a pull](#the-refs-of-a-pull), [the limits of the pull](#the-limits-of-the-pull)
- [Extra checkouts](#extra-checkouts)
- [`oshbx setup` and `oshbx diagnose`](#oshbx-setup-and-oshbx-diagnose)
- [The image](#the-image): [the base](#the-base), [a layer](#a-layer), [how to write a layer](#how-to-write-a-layer)
- [The policy](#the-policy)
- [Volumes](#volumes)
- [Writing a plugin](#writing-a-plugin)
- [Limits](#limits)

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds all that oshbx is given:

| Path              | What it holds                              |
| ----------------- | ------------------------------------------ |
| `config`          | The settings                               |
| `agents/<name>/`  | An agent, and what a session of it runs    |
| `plugins/<name>/` | A plugin                                   |
| `bases/<name>/`   | A base image, with the policy of a sandbox |

Every directory of `agents/` and `plugins/` is on.
The name of a directory is the word that chooses it:
`oshbx <agent>`. oshbx writes nothing in this folder and manages no links: to turn a bundled agent or plugin on,
copy its directory there, or link it.

`config` holds one setting a line, and `#` starts a comment; blanks and a comment may follow a value:

```ini
agent=opencode
base=alpine
```

`agent=` sets the default agent; `base=` sets the base
(`alpine` by default, resolved from `bases/` in config then bundled `bases/`);
`from=` (image/rootfs) and `template=` (OpenShell template) skip local builds for driverless use.

Three locations more:

| What                                        | Where                                                            |
| ------------------------------------------- | ---------------------------------------------------------------- |
| What was pushed, conflicts, locks           | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/`              |
| The profiles of OpenShell, which setup reads | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`         |
| Scratch, removed when the command ends      | `${TMPDIR:-/tmp}/oshbx/`                                         |

The image is the Docker tag `oshbx-sandbox`: one for the machine.

## Sessions

A session runs an agent in the sandbox of a repository:

```sh
cd my-project
oshbx           # the default agent
oshbx claude    # an agent named
```

`dir` is a directory of a project; it defaults to the current directory.
There is one sandbox for a repository: oshbx acts on the top level of the repository that `dir` is in,
and a session starts the agent in `dir` itself.
A session ends with the exit status of the agent.
Any other command ends with 0, or with another status:
most end with a message that starts with `ERROR:` and says what to do; a push whose own step fails, as an upload,
ends with the status of that step, after what the CLI printed.
`oshbx push` needs the sandbox that a session or a rebuild made.
Without one it says to run `oshbx <dir>`, which makes it.
`oshbx setup`, `oshbx ls`, `oshbx prune [--volumes]`, `oshbx halt`, `oshbx diagnose`,
and `oshbx --version` (`-v`) take no directory: a word after them prints the usage.

In order, a session:

1. Runs the `session_pre` hooks of the agent and of the plugins.
1. Brings the sandbox up to date, when no other session uses it: the image is built when what goes into it changed,
   and the sandbox is created, started, or replaced (after a pull of the work it still holds).
   It is replaced when its layout, image, policy or volumes changed,
   and when it lacks the volume of a directory oshbx syncs into.
1. Pushes the working tree, when the session is the first on the sandbox.
1. Runs the agent, in the directory that was named.
1. Pulls, whatever the exit status of the agent was.

The sandbox is stopped when the last session on it ends.
Additional sessions (of the same agent or another) join the running sandbox.

While a session runs, `oshbx push`, `oshbx stop`, `oshbx rebuild` and `oshbx discard` are refused,
since each would overwrite or delete what the agent works on.
`oshbx pull` runs alongside a session, and leaves the sandbox to it.

Nothing syncs on its own.
An edit made on the host during a session reaches the sandbox when a session starts that pushes.
The work of the agent comes back with `oshbx pull` meanwhile, and with the pull at the end of the session.

### Working side by side

Start a second session while the first runs, with `oshbx` or `oshbx claude` from another terminal of the repository:
it joins.
A session that joins pulls the work of the running sessions first, uploads nothing,
and starts its agent in the same sandbox, on the same tree.
It stops instead when the image would be built again or the sandbox would be replaced:
a session that joins never rebuilds nor replaces anything.
It stops too when its pull fails.
In both cases the sandbox is left to the session that runs.

Each session pulls when it ends.
The sandbox stays up until the last one is gone.

### What sharing costs

The agents on a sandbox share one image, one policy and one HOME.
They are not isolated from each other: one can run the binary of another, change its configuration,
and steer the others through the files in the tree, such as `CLAUDE.md` or `AGENTS.md`.
Put two agents on one tree only when each may be trusted with that.

## How a push works

`oshbx push` sends the working tree to the sandbox.
A session pushes before the agent starts.

1. Pulls first, when something was pushed before, and refuses while conflicts of a pull are unresolved.
1. Starts the sandbox, and sends it the commits it lacks, as a bundle.
1. Makes the checkout in the sandbox a copy of the branch, in the object format of the repository,
   and deletes there the files deleted here.
1. Uploads the working tree as it is, uncommitted edits included, from a copy it makes first.
   Gitignored files are not sent and an empty checkout is not sent.
   A submodule, and a repository cloned inside the checkout, arrive as a plain directory without its `.git`:
   read as a git of their own reads them.
1. Runs `push_clean` of every agent and plugin, then every `push_post`: what they add goes in through them.
1. Records the tree the sandbox holds.
   It is the base of the next pull.

After the upload, oshbx names the files the sandbox does not hold as they are here,
when the upload left some out or changed some.
A link goes in as the link, and nothing of where it points.
A file that goes through a clean filter here
(git-lfs, git-crypt) goes in as it is on disk, since the sandbox has no filter, and is not named.
The git identity of the repository (`user.name` and `user.email`) goes along.
The sandbox is stopped when the command ends.

## How a pull works

`oshbx pull` brings the work of the sandbox back as a three-way merge made by git itself.
The base is the tree at the push, yours is the working tree, and theirs is the tree of the sandbox.

- A file that only the sandbox changed is updated.
  One that only you changed stays as it is.
  One that both changed, differently, is a conflict.
- Edits come back uncommitted: they are read, then committed.
  Your index is never touched to read your working tree.
- The commits of the agent move the branch forward when they sit on top of the commit that was pushed,
  and nothing is in the way: a merge of your own, or a file both staged and modified.
  Otherwise they are kept under `refs/oshbx-sync/<sandbox>`, and the message says so.
- A sandbox whose history left the pushed commit behind (a reset, a checkout, an amended commit) is refused.
  `oshbx pull --force` merges its tree anyway, with the same protection.
- A submodule counts as its files: an edit below it comes back into the working tree of the host's submodule,
  uncommitted.
  A conflict inside one stays out of the index: edit the file, or take a side as the message says.
- Before anything is written, the pull refuses, naming the path and the way out:
  a path a sparse checkout leaves out here, an ignored file in the way of one the sandbox added,
  a file the sandbox made under a submodule that is not checked out here,
  or a directory that the sandbox made a file of while it still holds files the merge does not delete.
- A file behind a clean filter here (git-lfs, git-crypt) goes in as it is on disk,
  and one the sandbox adds comes back that way.
  An edit the sandbox made to one is not merged: yours is kept, as a conflict whose other version is in stage 3.
- A checkout on a branch without a commit, as after `git checkout --orphan`, is pulled as uncommitted work.
- A checkout in another object format than the repository here cannot be read: a pull pulls nothing and says so.
  `oshbx discard` forgets the sandbox.

What a pull never does:

- Undo work that was not committed here.
- Take over `.gitignore` or `.gitattributes`: the ones here decide.
- Write an ignored path, a rename onto an ignored name, or anything under `.git`.
- Write through a link.
- Write a path the merge does not name.

### Conflicts

The stages of a conflict go into the index, so `git status` shows them:

```sh
git checkout --ours -- <file> && git reset -q -- <file>    # keep yours
git checkout --theirs -- <file> && git add <file>          # take the sandbox's
```

When yours deleted the file and the sandbox edited it, keep yours with `git rm -- <file>`.

Until every conflict is resolved, oshbx refuses to pull, push or start.
`oshbx stop` is the exception: it pulls nothing while they are unresolved, says so, and stops the sandbox.
A conflict that could not go into the index, because a merge of your own is in progress, a staged version would be lost,
or the file is inside a submodule at any depth, is listed as not in the index: its file keeps the content oshbx wrote,
so edit it, or take a side with `git restore --source=<ref> --worktree -- <file>`
(for a file inside a submodule, `git show <ref>:<file> > <file>`).
That is not so for a file whose version of the host is kept: `.gitignore`, `.gitattributes`,
or an edit of yours that the sandbox undid.
When one of them could not go into the index, nothing is left to you, and it blocks nothing.

A pull that stops leaves the work in the sandbox, and the next `oshbx pull` offers it again.
A pull that was interrupted is finished by the next `oshbx pull`.

### The state folder

`${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` holds:

| File                           | What it holds                                                            |
| ------------------------------ | ------------------------------------------------------------------------ |
| `<sandbox>.env`                | What was pushed: the directories, the branch, the commit and the tree    |
| `<sandbox>.<plugin>-<id>.env`  | The same, for an extra checkout                                          |
| `<sandbox>.conflicts`          | The conflicts of the last pull that are unresolved, or a pull cut short  |
| `<sandbox>.<plugin>-<id>.conflicts` | The same, for an extra checkout                                     |
| `<sandbox>.sync.lock`          | Held by every command for its run                                        |
| `<sandbox>.<agent>.<pid>.lock` | Held by a session for as long as it runs                                 |
| `<plugin>-<id>.lock`           | Held while an extra checkout is synced                                   |
| `profiles.sha256`              | The profiles, as last set up                                             |

A sandbox that oshbx finds without a state file is refused as unknown: what it holds cannot be known.

### The refs of a pull

Each pull leaves versions of the tree in the repository on the host, so that nothing is lost:

| Ref                                             | What it holds                                   |
| ----------------------------------------------- | ----------------------------------------------- |
| `refs/oshbx-sync/<sandbox>.host`                | Yours, as it was before the pull                |
| `refs/oshbx-sync/<sandbox>.sandbox`             | The tree of the sandbox                         |
| `refs/oshbx-sync/<sandbox>.merged`              | What the merge meant to write                   |
| `refs/oshbx-sync/<sandbox>`                     | Commits that could not move the branch          |
| `refs/oshbx-sync/<sandbox>-<commit>`            | Commits of a later pull, while earlier ones are kept under the plain ref |
| `refs/oshbx-sync/<sandbox>.discarded-<stamp>`   | What `oshbx discard` kept                       |

### The limits of the pull

- Gitignored paths are neither sent nor brought back.
- With `core.autocrlf` on, oshbx refuses to run: it could not tell an edit from a conversion of line endings.
- A clean filter (git-lfs, git-crypt) runs here only.
  An edit the sandbox makes to a file behind one comes back as a conflict that keeps yours.
  A commit the sandbox makes of such a file is fast-forwarded as it is,
  with the file as it is on disk and not what the filter would have put there: tell the agent not to commit such files.
- The repository needs a commit.
  A shallow clone is refused, since a bundle cannot carry cut history: run `git fetch --unshallow` first.
- `$HOME` and `/` are refused as the repository.

## Extra checkouts

A plugin can bring a second repository into the sandbox, synced as the project is: an extra checkout.
Its `checkouts` hook prints one line per checkout, with an id,
the directory on the host and the directory in the sandbox, separated by tabs:

```text
store-abc123	/home/me/stores/abc123	/sandbox/store-abc123
```

oshbx checks each line before anything is synced:

- The id is a letter or a digit, then letters, digits and `-`.
- The sandbox directory is directly below `/sandbox/`, and does not overlap the project.
  It is a volume of its own, mounted there: the agent cannot move it.
- No other checkout names the same sandbox directory.
- The host directory is a git repository.

A hook that fails, or a line that fails a check, is a warning: that checkout is left out.

An extra checkout is pushed after the project and pulled with it.
The `push_clean` and `push_post` hooks do not run for it, and `push_all_post` runs once everything is pushed.
Its state file is `<sandbox>.<plugin>-<id>.env`.

A store that is declared while its sandbox exists means the sandbox is made anew at its next start, after its pull:
its volumes are fixed when it is created.

## `oshbx setup` and `oshbx diagnose`

`oshbx setup` gives the sandboxes their credentials.
It reads each profile in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`, and imports it into OpenShell,
or updates it when it is there already.
For each credential that a profile names, it asks every agent and plugin in turn for the value,
through the `secret` hooks, then creates the provider of the profile with them, or updates it.
A value never stands on a command line.
Sandboxes that run apply the update.
The credentials of a profile are those its `env_vars` names, inline or as a block list,
as `openshell profile export` writes them.

oshbx keeps a stamp of the profiles as they were set up.
A profile added or changed since stops the next session with `run 'oshbx setup'`, before the sandbox is touched.
The change takes effect when oshbx replaces the sandbox.

`oshbx diagnose` checks the `openshell` CLI, gateway, profiles, providers, agents, the active driver
or sandbox source (`from=`/`template=`), and that the gateway runs the compute driver the plugin that is on names,
then runs `diagnose` hooks (`plugins/docker` checks Docker and `oshbx-sandbox`).

`oshbx ls` prints one line per sandbox of oshbx: its name, the top level of its checkout,
and the agents with a session on it.
When the gateway does not answer, it stops with an error.
`oshbx halt` stops every sandbox of oshbx that no session uses.
OpenShell starts again every sandbox that ran when its gateway stopped,
so `oshbx halt` belongs in a script that runs at boot.

`oshbx prune` deletes every sandbox of oshbx that is stopped, that no session or command uses,
and whose checkouts are as the last push or pull left them.
A sandbox that holds unsynced work, that cannot be read or that has no state file is kept and named,
with the command that deals with it.
The state of a sandbox OpenShell no longer lists is removed.
So are the images oshbx no longer uses.
`--volumes` also removes the volumes its agents persisted.

## The image

Every sandbox runs the same image, the Docker tag `oshbx-sandbox`: the base,
then one layer for each agent and each plugin that brings a tool.
Old images are removed when a command ends, except one a sandbox still runs from,
which stays until that sandbox is gone.

### The base

`bases/<name>/` holds a `Dockerfile` and `policy.yaml`,
the half of the policy of a sandbox that does not depend on what is on.
The base ends as a user with a fixed number (`USER 1000`), with `git` in it and `HOME=/sandbox`.
The user of the image owns the volumes that oshbx creates.
`base=` in `config` selects the base; `alpine` is the default.

### A layer

`image/Dockerfile`, in the directory of an agent or a plugin, starts with

```dockerfile
ARG BASE
FROM ${BASE}
```

and adds one thing: the tool.
The layers are built on the base in name order, the agents first, then the plugins.
A layer is built again when what goes into it changed, and the sandbox is replaced at its next start,
after a pull of the work it still holds.

`lib/oshbx/sandbox.AGENTS.md` holds the instructions of oshbx for every agent:
what the sandbox it runs in is and what it cannot do.
The file of instructions of an agent, under its `image/`, is a link to it: the build follows links.
An agent outside the checkout links to it by absolute path, or copies it.

### How to write a layer

- Pin every image by its digest, in `FROM` and in `COPY --from=`.
  The lint of the repository refuses one without.
- A layer that runs commands starts with `USER root` and ends with `USER 1000`.
- A binary built for one libc only is chosen in the layer, or the build fails naming the base that has no binary.
  The base is read from `/etc/os-release`.
- Keep the files of the layer under `/usr`, `/etc` or `/sandbox`:
  the policy of the base lets a sandbox read nothing else outside its home.
  The `openspec` plugin installs under `/usr/local` for that reason.
- Check the tool in an `image_built` hook, with `oshbx_runs`: it runs `<plugin> --version` in the image with no network,
  and stops oshbx when that fails.

oshbx checks the final image before it uses it: its user is a number, `git --version` runs with no network,
and the `image_built` hooks pass.
When a check fails, the tag is removed, and the next oshbx builds the image again.
From its first build on, the image counts as unchecked:
a build that a signal cuts short leaves no tag the next session would trust.

`oshbx rebuild` builds the whole chain again without the cache, and makes the sandbox anew,
with the volumes of the extra checkouts the `checkouts` hooks name.
It runs no agent.

## The policy

The policy of a sandbox has two halves.

`bases/<name>/policy.yaml` is the half that does not change with what is on: the rules of the file system and the rest.
It names no network rules.

Each `network.yaml`, in the directory of an agent or a plugin, holds the network rules that its tool needs.
They are written as the entries that go under `network_policies:` in a policy of OpenShell, two spaces in:

```yaml
  mine_api:
    name: The API of the tool
    endpoints:
      - host: api.example.com
        port: 443
        protocol: rest
        access: read-write
        enforcement: enforce
    binaries:
      - path: /usr/local/bin/mine
```

oshbx assembles the policy before a sandbox is made: the base, then the entries of every agent and every plugin,
in name order.
The rules of a fragment:

- Each key is used once, across all the fragments together.
- No `network_middlewares:` in a fragment.
- The directories of the volumes mounted read-only are added to `read_only` of the base policy,
  which writes that list on one line.
  A fragment leaves it alone.

The policy assembled is checked, and linted with `openshell policy lint`, before anything is built.

## Volumes

A volume keeps what must outlive a sandbox, or brings in what exists already.

- `oshbx_persist DIR SUFFIX`, in `plugin.sh`: the volume `<sandbox>-SUFFIX` is mounted at DIR, read-write.
  DIR is an absolute path without blanks or quotes, and SUFFIX a name of letters, digits, `.`, `_` and `-`.
  It is made when the sandbox is, and it outlives the sandbox.
- `oshbx_mount VOLUME DIR [ro]`: the volume VOLUME is mounted at DIR, read-only with `ro`.
  A volume that is missing is made when the sandbox is.

A volume that oshbx makes gets the labels OpenShell asks of a volume that a sandbox may mount.
One that is persisted is made the property of the user of the image, so that the agent can write in it.
A mounted one keeps its owner.

The volumes of the synced directories are oshbx's own: `<sandbox>-checkout` for the checkout of the project,
and `<sandbox>-checkout.<plugin>.<id>` for each extra checkout.
The suffix `checkout`, and every suffix that starts with `checkout.`, is refused to an agent or a plugin.
Each sandbox gets these volumes anew, so that nothing of a former checkout survives in them,
and `oshbx discard` of a sandbox that is gone removes them.
The volumes of the agents and plugins are removed only by `oshbx prune --volumes`.

The volumes reach OpenShell via a volume-capable driver plugin
(such as `plugins/docker`, which needs `allow_driver_config = true` in the gateway).

A changed set of volumes, like a changed image or a changed policy, replaces the sandbox at its next start,
after its pull.
A synced directory the sandbox does not mount yet does the same; one that is no longer synced changes nothing.

## Writing a plugin

An agent or a plugin is a directory in `agents/` or `plugins/` of the configuration folder.
The smallest are `plugins/skills` and `plugins/pass`, in the repository of oshbx.

| File               | What it is                                                                                 |
| ------------------ | ------------------------------------------------------------------------------------------ |
| `plugin.sh`        | Required for agents; optional for plugins that have `image/`, `network.yaml`, or `sandbox.sh` |
| `sandbox.sh`       | Functions that run in the sandbox, in POSIX sh                                             |
| `image/Dockerfile` | A layer on the base image                                                                  |
| `network.yaml`     | The network rules the tool needs                                                           |
| `README.md`        | What the agent or the plugin adds                                                          |

The rules:

- The name of the directory is the name of the agent or plugin: a lowercase letter, then lowercase letters,
  digits and `-`.
  No agent has the name of a command, nor the name `sync`: the lock of a session of it would be the lock of every sync.
- Functions and globals start with that name, with `-` as `_`, as `skills_push_clean`.
- Hooks are functions named `<name>_<hook>`.
- `plugin.sh` is sourced by every command but `oshbx ls` and `oshbx halt`.
  It is fast, and it is safe to source.
- A hook that fails ends the command, as a failed command would.
  What must not stop a session warns, and returns 0.
- Plugins share one shell with the core and with each other: there is no isolation.
  A global with the wrong name breaks another plugin, or the core.

The declarations, called from `plugin.sh` while oshbx sources it:

| Declaration                    | What it declares                                                                     |
| ------------------------------ | ------------------------------------------------------------------------------------ |
| `oshbx_agent CMD [ARG...]`     | What a session of the agent runs in the sandbox. An agent calls it once, a plugin never |
| `oshbx_driver [COMPUTE_DRIVER]` | Declares this plugin as the compute driver. One that names it gets the driver hooks of oshbx, which a hook of the plugin may replace |
| `oshbx_persist DIR SUFFIX`     | A volume `<sandbox>-SUFFIX` at DIR, read-write: what is in it outlives the sandbox    |
| `oshbx_mount VOLUME DIR [ro]`  | The volume VOLUME at DIR, read-only with `ro`                                        |

Driver plugins may also define optional `<name>_driver_*` hooks
(`driver_preflight`, `driver_image_build`, `driver_image_stale`, `driver_image_id`, `driver_image_run`,
`driver_image_cleanup`, `driver_image_prune`, `driver_volumes_prepare`, `driver_volumes_rm_synced`,
`driver_volumes_rm_orphans`, `driver_volumes_leftover`, `driver_marker_fragment`, `driver_create_args`);
`lib/oshbx/compute_driver.sh` provides them to a plugin that declares its compute driver.

The hooks. oshbx calls each one that is defined: the agents first, then the plugins, each in name order.

- `setup_pre` runs in `oshbx setup`, before the profiles.
- `setup_post` runs in `oshbx setup`, after the profiles and before the stamp that says they are set up.
- `secret` is asked for a credential of a profile, until a hook gives it.
- `diagnose` runs in `oshbx diagnose`, after the checks of the core.
- `session_pre` runs when a session starts: the agent of the session, then the plugins,
  before anything is built or pushed.
- `push_clean` runs for every agent and plugin after the upload of the project, and before any `push_post`.
- `push_post` runs for every agent and plugin after every `push_clean`.
- `push_all_post` runs once the project and every extra checkout are pushed.
- `checkouts` runs before a push, a rebuild and a session, and names the extra checkouts of the plugin.
- `image_built` runs once for each build of the image, on the final image.

Three of them are read by oshbx rather than just run:

| Hook            | What oshbx reads                                                                                                      |
| --------------- | --------------------------------------------------------------------------------------------------------------------- |
| `secret NAME`   | The value of the credential NAME, one line. Exit 0 with the value, 1 when the hook does not give it, 2 after printing why the credential is missing, which ends the setup with that text. `PROFILE_ID` names the profile asked about |
| `checkouts`     | One line per extra checkout: `id<TAB>host directory<TAB>sandbox directory`. Exit 0                                    |
| `diagnose`      | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command; follow it with `|| DIAG_FAILED=1` |

`sandbox.sh` holds functions named `oshbx_<command>`, in POSIX sh, and nothing else that runs:
its text is sent on every call of `rsh`, with the fragments of the others and the part of the core.
The agent of a session runs in a login shell, so what `/etc/profile.d` puts on the PATH reaches it.

What a hook can read:

| Name                              | What it is                                                                  |
| --------------------------------- | --------------------------------------------------------------------------- |
| `SANDBOX_NAME`                    | The sandbox                                                                 |
| `TOP`                             | The top level of the repository, on the host                                |
| `TARGET`                          | Its directory in the sandbox                                                |
| `PREFIX`                          | The directory of the session, inside the repository                         |
| `CMD`                             | The command: `session`, `push`, `pull`, `stop`, `rebuild`, `discard`, `prune`, `setup` or `diagnose` |
| `AGENT`                           | The agent of a session; empty for every other command                       |
| `STATE`, `STATE_DIR`              | The state file of the checkout being synced, and its folder                 |
| `WORK`                            | The scratch directory, once `work_dir` ran                                  |
| `CHECKOUTS`                       | The extra checkouts of the push, the rebuild and the session                |
| `PROFILE_ID`                      | The profile whose credential is asked for                                   |
| `IMAGE`                           | The final image of the chain                                                |
| `INPUTS`                          | The hash of what the image is built from, in `image_built`                  |
| `OSHBX_CFG`, `OPENSHELL_CFG`      | The configuration folders of oshbx and of OpenShell                         |
| `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR` | The agent or plugin whose hook runs, and its directory                      |

The helpers:

| Helper                               | What it does                                                                          |
| ------------------------------------ | ------------------------------------------------------------------------------------- |
| `sx [--] CMD [ARG...]`               | Runs a command in the sandbox, without a login shell                                   |
| `rsh CMD [ARG...]`                   | Runs `oshbx_CMD` of `sandbox.sh` in the sandbox                                        |
| `up SRC PARENT [--no-git-ignore]`    | Uploads the file or directory SRC of the host into the sandbox directory PARENT        |
| `down SRC DST`                       | Downloads SRC of the sandbox to DST on the host                                        |
| `work_dir`                           | Makes the scratch directory, in `WORK`                                                 |
| `oshbx_runs [CMD]`                   | Runs CMD, by default the plugin, as `CMD --version` in the final image with no network, and stops oshbx when it does not run |
| `oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` | Puts the entries named of the host directory HOSTDIR, or all of it, into `SANDBOXDIR/NAME` in the sandbox, links followed. Returns 1 when that fails |
| `cp_follow SRC NAME STAGE`           | Puts the entry NAME of the host directory SRC, or all of it when NAME is `.`, into the existing directory STAGE. Links are followed |
| `log TEXT`                           | Prints `==> TEXT`                                                                     |
| `clean`                              | Strips control characters from what it reads: use it for what the sandbox prints       |
| `osx ARGS...`                        | The `openshell` CLI, with nothing on its input and no lock handed on                   |
| `die TEXT...`                        | Prints the error and ends the command                                                  |

## Limits

- Linux, with the tools of GNU or of busybox: oshbx is not tested elsewhere.
- One image for the machine.
  Turning an agent or a plugin with a layer on or off builds the image again, for every repository.
- A session that joins does not push: what changed on the host reaches the sandbox when a session starts that pushes.
- The agents on a sandbox are not isolated from each other, and neither are the plugins.
- A sync lock is waited for up to a minute, then the command gives up.
- A submodule arrives in the sandbox as a plain directory, without its `.git`.
  An agent cannot commit inside it there: edits below it come back uncommitted.
- The agent can delete the files of a synced directory, though it cannot move the directory.
- Gitignored paths are not synced.
- The sandbox is stopped when the last command or session ends.
- The `claude` agent and the `mise` plugin bring binaries for x86_64 only.
