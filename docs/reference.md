# The reference of oshbx

The [README](../README.md) says what oshbx does and how to start with it.
This page gives the detail.

- [The configuration folder](#the-configuration-folder)
- [Sessions](#sessions)
- [Pushes](#pushes)
- [Pulls](#pulls), with [conflicts](#conflicts), [the state folder](#the-state-folder),
  [the refs of a pull](#the-refs-of-a-pull), and [the limits of the pull](#the-limits-of-the-pull)
- [Extra checkouts](#extra-checkouts)
- [`oshbx setup` and `oshbx diagnose`](#oshbx-setup-and-oshbx-diagnose)
- [The image](#the-image), with [the base](#the-base), [a layer](#a-layer),
  and [how to write a layer](#how-to-write-a-layer)
- [The policy](#the-policy)
- [Volumes](#volumes)
- [Writing a plugin](#writing-a-plugin)
- [Limits](#limits)

## The configuration folder

`${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` contains everything that oshbx works from:

| Path              | What it holds                              |
| ----------------- | ------------------------------------------ |
| `config`          | The settings                               |
| `agents/<name>/`  | An agent, and what a session of it runs    |
| `plugins/<name>/` | A plugin                                   |
| `bases/<name>/`   | A base image, with the policy of a sandbox |

Each entry of `agents/` and `plugins/` counts as enabled.
An entry appears as a directory or a link to one.
The name of a directory gives the word that chooses it: `oshbx <agent>`.
The bundled agents and plugins remain off until `oshbx plugins enable NAME...` links one there.
`oshbx plugins disable NAME...` removes that link alone.
A directory of the user's stays.
`oshbx plugins` prints a line for each with its kind, `on` or `off`, its name and `bundled` or the path of the entry.

oshbx writes nothing else in the folder.

`config` contains one setting a line, and `#` starts a comment.
Blanks and a comment may follow a value:

```ini
agent=opencode
base=alpine
```

`agent=` sets the default agent.
`base=` sets the base, `alpine` by default, resolved from `bases/` in config then from the bundled `bases/`.
The keys `from=` and `template=` skip local builds for driverless use.
`from=` gives an image or a rootfs, and `template=` an OpenShell template.

Other places:

| What                                        | Where                                                            |
| ------------------------------------------- | ---------------------------------------------------------------- |
| What a push recorded, conflicts, locks           | `${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/`              |
| The profiles of OpenShell that setup reads, with the `profile.yaml` of each enabled plugin | `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`         |
| Scratch, removed when the command ends      | `${TMPDIR:-/tmp}/oshbx/`                                         |
| The paths that every push of a repository sends, as `oshbx.with` | The local git configuration of the repository, `.git/config` |

The image has the Docker tag `oshbx-sandbox`, one for the machine.

## Sessions

A session runs an agent in the sandbox of a repository:

```sh
cd my-project
oshbx           # the default agent
oshbx claude    # an agent named
```

`dir` stands for a directory of a project.
It defaults to the current directory.
One sandbox belongs to each repository. oshbx acts on the top level of the repository that contains `dir`,
and a session starts the agent in `dir` itself.
A session ends with the exit status of the agent.
Any other command ends with 0 or with another status.
Most end with a message that starts with `ERROR:` and says what to do.
A push whose own step fails, as an upload, ends with the status of that step,
after what the `openshell` command printed.
`oshbx push` needs the sandbox that a session or a rebuild made.
Without one it says to run `oshbx <dir>`, which makes it.
`oshbx setup`, `oshbx ls`, `oshbx prune [--volumes]`, `oshbx halt`, `oshbx diagnose`, `oshbx completion bash|zsh|fish`,
`oshbx plugins`, `oshbx --version` and `-v` take no directory: a word after them prints the usage.
`oshbx plugins enable NAME...` and `oshbx plugins disable NAME...` take names and no directory,
and any other word after `oshbx plugins` prints the usage.

In order, a session:

1. Runs the `session_pre` hooks of the agent and of the plugins.
1. Brings the sandbox up to date when no other session uses it. oshbx builds the image when what goes into it changed,
   and it creates, starts, or replaces the sandbox,
   after a pull of the work still in it. oshbx replaces it when its layout, image, policy or volumes changed,
   and when it lacks the volume of a directory oshbx syncs into.
1. Pushes the working tree, when the session comes first on the sandbox.
1. Runs the agent, in the directory given on the command line.
1. Pulls, whatever exit status the agent returns.

oshbx stops the sandbox when the last session on it ends.
More sessions, of the same agent or another, join the running sandbox.

oshbx refuses `oshbx push`, `oshbx stop`, `oshbx rebuild` and `oshbx discard` while a session runs,
since each would overwrite or delete what the agent works on.
`oshbx pull` runs alongside a session, and leaves the sandbox to it.

Each sync comes from a command.
An edit made on the host during a session comes to the sandbox when a session starts that pushes.
The work of the agent comes back with `oshbx pull` meanwhile, and with the pull at the end of the session.

### Working side by side

Start a second session while the first runs, with `oshbx` or `oshbx claude` from another terminal of the repository:
it joins.
A session that joins pulls the work of the running sessions first.
It doesn't upload, and it starts its agent in the same sandbox, on the same tree.
It stops instead when the image needs a rebuild or the sandbox needs a replacement.
A session that joins never rebuilds nor replaces anything.
It stops too when its pull fails.
In both cases the session that runs keeps the sandbox.

Each session pulls when it ends.
The sandbox stays up until the last one has ended.

### What sharing costs

The agents on a sandbox share one image, one policy, and one HOME.
They lack isolation from each other.
One can run the binary of another, change its configuration, and steer the others through the files in the tree,
such as `CLAUDE.md` or `AGENTS.md`.
Put two agents on one tree when you trust each with that.

## Pushes

`oshbx push` sends the working tree to the sandbox.
A session pushes before the agent starts.

1. Pulls first, after an earlier push, and refuses while conflicts of a pull remain unresolved.
1. Starts the sandbox, and sends it the commits it lacks, as a bundle.
1. Makes the checkout in the sandbox a copy of the branch, in the object format of the repository,
   and deletes there the files deleted here.
1. Uploads the working tree as it stands, uncommitted edits included,
   from a copy it makes first. oshbx doesn't send gitignored files, except as described after this list,
   and doesn't send an empty checkout.
   A submodule, and a repository cloned inside the checkout, arrive as a plain directory without its `.git`:
   read as a git of their own reads them.
1. Runs `push_clean` of every agent and plugin, then every `push_post`: what they add goes in through them.
1. Records the tree of the sandbox.
   It forms the base of the next pull.

After the upload, oshbx names the files the sandbox doesn't hold with the content they have here,
when the upload left some out or changed some.
A link arrives as a link, without its target.
The file that passes through a clean filter here, git-lfs or git-crypt, goes in as it lies on disk,
since the sandbox has no filter, and oshbx doesn't name it.
The git identity of the repository, `user.name` and `user.email`, goes along.
The checkout in the sandbox gets the `origin` of the repository on the host too, without the user,
and the password of its URL. oshbx stops the sandbox when the command ends.

A gitignored path goes in when the command lists it with `--with PATH` or `-w PATH`: `oshbx --with .env claude`,
or `oshbx push --with .env`.
Repeat the option for more paths, each relative to where oshbx runs.
Each command sends the paths it lists.
The pairs go right after `push` and before the words of a session: `oshbx --with .env push` prints the usage.
`git config --local --add oshbx.with .env` sends a path on every push of
that repository. oshbx reads each path of `oshbx.with` relative to the top level of the repository.
`git config --local --unset oshbx.with PATH` takes one path out of the key,
and `git config --local --unset-all oshbx.with` takes them all out.
Each path lies inside the repository, and oshbx refuses `.`: it would send every ignored path.
A pattern in quotes goes in as a shell reads it.
The quotes keep the shell from expanding it: `oshbx push --with 'secrets/*.pem'` sends the `.pem` files of `secrets`,
since `*` stays in its directory, and `**/` reaches the directories below, as in `oshbx push --with 'secrets/**/*.pem'`.
A directory goes in by its name alone, while a pattern that matches a directory and nothing below it stops the push.
The checkout in the sandbox ignores a path that went in this way and that git ignores on the host,
so `git status` there doesn't list it.
A path that git doesn't ignore goes in as any push sends it, and an edit the agent makes to it comes back with a pull.
A path missing from the host, one that lies outside the repository,
or a pattern without a match among the ignored paths, stops the push before any upload.
A path that went in this way remains in the sandbox until oshbx replaces the sandbox:
a later push that doesn't send it leaves it as it stands.

## Pulls

`oshbx pull` brings the work of the sandbox back as a three-way merge made by git itself.
The base comes from the tree at the push.
Yours comes from the working tree and theirs from the tree of the sandbox.

- A file that the sandbox changed by itself comes back with its version.
  One that you alone changed remains as it stands.
  One that both changed, differently, comes back as a conflict.
- Edits come back uncommitted, for you to read
  before you commit them. oshbx never touches your index to read your working tree.
- The commits of the agent move the branch forward when they descend from the commit of the last push
  and with the way clear: a merge of your own, or a file both staged and modified.
  Otherwise oshbx keeps them under `refs/oshbx-sync/<sandbox>`, and the message says so.
- The pull refuses a sandbox whose history left the pushed commit behind, as after a reset, a checkout,
  or an amended commit.
  `oshbx pull --force` merges its tree anyway, with the same protection.
- A submodule counts as its files.
  Edits below it come back into the working tree of the host's submodule, uncommitted.
  A conflict inside one remains outside the index: edit the file, or take a side as the message says.
- Before oshbx writes anything, the pull refuses and gives the path and the way out:
  - A path that a sparse checkout leaves out here.
  - An ignored file in the way of one that the sandbox added.
  - A file that the sandbox made under a submodule without a checkout here.
  - A directory that the sandbox made a file of while it still holds files the merge doesn't delete.
- A file behind a clean filter here, git-lfs or git-crypt, goes in as it lies on disk,
  and one the sandbox adds comes back that way. oshbx doesn't merge an edit the sandbox made to one: it keeps yours,
  as a conflict whose other version lies in stage 3.
- A checkout on a branch without a commit, as after `git checkout --orphan`, comes back as uncommitted work.
- The pull can't read a checkout in another object format than the repository here.
  A pull then pulls nothing and says so.
  `oshbx discard` forgets the sandbox.

A pull never does the following:

- Undo work that has no commit here.
- Take over `.gitignore` or `.gitattributes`: the ones here decide.
- Write an ignored path, a rename onto an ignored name, or anything under `.git`.
- Write through a link.
- Write a path the merge doesn't name.

### Conflicts

The stages of a conflict go into the index, so `git status` shows them:

```sh
git checkout --ours -- <file> && git reset -q -- <file>    # keep yours
git checkout --theirs -- <file> && git add -- <file>  # take the sandbox's
```

When yours deleted the file and the sandbox edited it, keep yours with `git rm -- <file>`.
When the sandbox deleted the file and you edited it, take the sandbox's with `git rm -- <file>`.

The message of a pull prints the commands that apply to its conflicts, each with its paths.

Until you resolve every conflict, oshbx refuses to pull, push, or start.
`oshbx stop` alone goes ahead.
It pulls nothing while conflicts remain, and it says so before it stops the sandbox.
A conflict that couldn't go into the index appears as not in the index, and its file keeps the content oshbx wrote,
so edit it, or take a side with `git restore --source=<ref> --worktree -- <file>`.
For a file inside a submodule, `git show <ref>:<file> > <file>`.
That happens during a merge of your own, when the index has a staged version that the conflict would replace,
or when the file lies inside a submodule at any depth.
A file that keeps the version of the host behaves differently: `.gitignore`, `.gitattributes`,
or an edit of yours that the sandbox undid.
When one of them couldn't go into the index, you have nothing to resolve, and it doesn't block anything.

A pull that stops leaves the work in the sandbox, and the next `oshbx pull` offers it again.
The next `oshbx pull` finishes an interrupted pull.

### The state folder

`${XDG_STATE_HOME:-$HOME/.local/state}/oshbx-sync/` holds:

| File                           | What it holds                                                            |
| ------------------------------ | ------------------------------------------------------------------------ |
| `<sandbox>.env`                | The directories, the branch, the commit, and the tree   |
| `<sandbox>.<plugin>-<id>.env`  | The same, for an extra checkout                                          |
| `<sandbox>.conflicts`          | The conflicts of the last pull that remain unresolved, or a pull cut short  |
| `<sandbox>.<plugin>-<id>.conflicts` | The same, for an extra checkout                                     |
| `<sandbox>.sync.lock`          | Held by every command for its run                                        |
| `<sandbox>.<agent>.<pid>.lock` | Held by a session for as long as it runs                                 |
| `<plugin>-<id>.lock`           | Held while oshbx syncs an extra checkout                                   |
| `profiles.sha256`              | The profiles, as last set up                                             |

oshbx refuses a sandbox that it finds without a state file, since oshbx can't know what the sandbox contains.

### The refs of a pull

Each pull leaves versions of the tree in the repository on the host, so that you can find every version again:

| Ref                                             | What it holds                                   |
| ----------------------------------------------- | ----------------------------------------------- |
| `refs/oshbx-sync/<sandbox>.host`                | Yours, as before the pull                        |
| `refs/oshbx-sync/<sandbox>.sandbox`             | The tree of the sandbox                         |
| `refs/oshbx-sync/<sandbox>.merged`              | What the merge meant to write                   |
| `refs/oshbx-sync/<sandbox>`                     | Commits that couldn't move the branch          |
| `refs/oshbx-sync/<sandbox>-<commit>`            | Commits of a later pull, while the plain ref keeps the earlier ones |
| `refs/oshbx-sync/<sandbox>.discarded-<stamp>`   | What `oshbx discard` kept                       |

### The limits of the pull

- No push sends a gitignored path, and no pull brings one back. oshbx doesn't bring back a path
  that went in with `--with` or `oshbx.with` either: what the agent edits of it remains in the sandbox.
- With `core.autocrlf` on, oshbx refuses to run: it couldn't tell an edit from a conversion of line endings.
- A clean filter, git-lfs or git-crypt, runs on the host alone.
  An edit that the sandbox makes to a file behind one comes back as a conflict
  that keeps yours. oshbx fast-forwards a commit of such a file as it stands,
  with the file as it lies on disk and not what the filter would have put there:
  tell the agent not to commit such files.
- The repository needs a commit. oshbx refuses a shallow clone, since a bundle can't hold cut history:
  run `git fetch --unshallow` first.
- Neither `$HOME` nor `/` works as the repository.

## Extra checkouts

A plugin can bring a second repository into the sandbox, synced like the project: an extra checkout.
Its `checkouts` hook prints one line per checkout, with an id,
the directory on the host and the directory in the sandbox, separated by tabs:

```text
store-abc123	/home/me/stores/abc123	/sandbox/store-abc123
```

oshbx checks each line before it syncs anything:

- The id starts with a letter or a digit, then letters, digits and `-`.
- The sandbox directory lies directly below `/sandbox/`, and doesn't overlap the project.
  It gets a volume of its own, mounted there: the agent can't move it.
- No other checkout names the same sandbox directory.
- The host directory contains a git repository.

A hook that fails, or a line that fails a check, produces a warning: oshbx leaves that checkout out.

oshbx pushes an extra checkout after the project and pulls it together with the project.
The `push_clean` and `push_post` hooks don't run for it, and `push_all_post` runs at the end,
once oshbx has pushed everything.
It keeps its state in `<sandbox>.<plugin>-<id>.env`.

A store that a plugin declares while its sandbox exists means oshbx makes the sandbox anew at its next start,
after its pull: oshbx fixes the volumes of a sandbox when it creates it.

## `oshbx setup` and `oshbx diagnose`

`oshbx setup` gives the sandboxes their credentials.
A profile takes the form of a `*.yaml` in `${XDG_CONFIG_HOME:-$HOME/.config}/openshell/profiles/`,
or of the `profile.yaml` of an enabled plugin.
`oshbx setup` reads each one, and imports it into OpenShell, or updates it when OpenShell holds it already.
For each credential that a profile names, it asks every agent and plugin for the value, through the `secret` hooks,
then creates the provider of the profile with them, or updates it.
A value never stands on a command line.
Sandboxes that run apply the update.
Run `oshbx setup` again after you replace a key.
It hands the new value to OpenShell.
A profile takes its credentials from `env_vars`, inline or as a block list, as `openshell profile export` writes them.
When two profiles have one `id`, the setup stops before it asks OpenShell for anything. oshbx prints the `id`
and both files, and says how to keep one.

oshbx keeps a stamp of the profiles as they stood at setup.
A profile added or changed since stops the next session with `run 'oshbx setup'`, before oshbx touches the sandbox.
The change takes effect when oshbx replaces the sandbox.

`oshbx diagnose` checks the `openshell` command, the gateway, profiles, providers, agents,
the active driver or sandbox source, `from=` or `template=`,
and that the gateway runs the compute driver that the enabled plugin names, then runs `diagnose` hooks.
There `plugins/docker` checks Docker and `oshbx-sandbox`.
The profiles consist of the files of that folder and the `profile.yaml` of each enabled plugin.

`oshbx ls` prints one line per sandbox of oshbx with its name,
the top level of its checkout and the agents with a session on it.
When the gateway doesn't answer, it stops with an error.
`oshbx halt` stops every sandbox of oshbx that no session uses.
OpenShell starts again every sandbox that ran when its gateway stopped,
so `oshbx halt` belongs in a script that runs at boot: a unit of systemd on Linux, a LaunchAgent on macOS.

`oshbx prune` deletes every sandbox of oshbx that has stopped, that no session or command uses,
and whose checkouts match what the last push or pull left. oshbx keeps and prints the sandbox that holds unsynced work,
that oshbx can't read or that has no state file,
with the command that deals with it. oshbx removes the state of a sandbox that OpenShell no longer lists.
It removes the images that oshbx no longer uses as well.
`--volumes` also removes the volumes its agents persisted.

`oshbx completion bash`, `oshbx completion zsh` and `oshbx completion fish` print the completion script of that shell.
It works without a configuration and outside any repository.
A shell rc can load the script at each start.

## The image

Each sandbox runs the same image, the Docker tag `oshbx-sandbox`: the base,
then one layer for each agent and each plugin that brings a tool. oshbx removes old images when a command ends,
except one a sandbox still runs from, which remains until that sandbox no longer exists.

### The base

`bases/<name>/` holds a `Dockerfile` and `policy.yaml`,
the half of the policy of a sandbox that doesn't depend on the enabled agents and plugins.
The base ends as a user with a fixed number, given by `USER 1000`, with `git` in it and `HOME=/sandbox`.
The volumes that oshbx creates belong to the user of the image.
`base=` in `config` selects the base. oshbx defaults to `alpine`.

### A layer

`image/Dockerfile`, in the directory of an agent or a plugin, starts with

```dockerfile
ARG BASE
FROM ${BASE}
```

and adds one thing: the tool. oshbx builds the layers on the base in name order, the agents first,
then the plugins. oshbx builds a layer again when what goes into it changed,
and it replaces the sandbox at its next start, after a pull of the work still in it.

`lib/oshbx/sandbox.AGENTS.md` holds the instructions of oshbx for every agent:
what kind of sandbox it runs in and what it can't do.
The file of instructions of an agent, under its `image/`, comes as a link to it: the build follows links.
An agent outside the checkout links to it by absolute path, or copies it.

### How to write a layer

- Pin every image by its digest, in `FROM` and in `COPY --from=`.
  The lint of the repository refuses one without.
- A layer that runs commands starts with `USER root` and ends with `USER 1000`.
- The layer chooses a binary of one libc, or the build fails and gives the base that has no binary.
  The base comes from `/etc/os-release`.
- Keep the files of the layer under `/usr`, `/etc` or `/sandbox`:
  the policy of the base lets a sandbox read nothing else outside its home.
  The `openspec` plugin installs under `/usr/local` for that reason.
- Check the tool in an `image_built` hook, with `oshbx_runs`: it runs `<plugin> --version` in the image with no network,
  and stops oshbx when that fails.

oshbx checks the final image before it uses it: its user has a fixed uid, `git --version` runs without network access,
and the `image_built` hooks pass.
When a check fails, oshbx removes the tag, and the next oshbx builds the image again.
From its first build on, oshbx counts the image as unchecked.
A build that a signal cuts short doesn't leave a tag for the next session to trust.

`oshbx rebuild` builds the whole chain again without the cache, and makes the sandbox anew,
with the volumes of the extra checkouts the `checkouts` hooks name.
It doesn't run an agent.

## The policy

The policy of a sandbox has two halves.

`bases/<name>/policy.yaml` holds the half that doesn't change with the enabled agents and plugins:
the rules of the file system and the rest.
It has no network rules.

Each `network.yaml`, in the directory of an agent or a plugin, holds the network rules that its tool needs.
Write them as the entries that go under `network_policies:` in a policy of OpenShell, two spaces in:

```yaml
  mine_api:
    name: API of the tool
    endpoints:
      - host: api.example.com
        port: 443
        protocol: rest
        access: read-write
        enforcement: enforce
    binaries:
      - path: /usr/local/bin/mine
```

oshbx assembles the policy before it makes a sandbox.
It starts from the base and then adds the entries of every agent and every plugin, in name order.
The rules of a fragment:

- Each key appears once, across all the fragments together.
- No `network_middlewares:` in a fragment.
- The directories of the volumes that oshbx mounts readonly go into `read_only` of the base policy,
  which writes that list on one line.
  A fragment leaves it alone.

oshbx checks the assembled policy, and lints it with `openshell policy lint`, before it builds anything.

## Volumes

A volume keeps what must last longer than a sandbox, or brings in what exists already.

- `oshbx_persist DIR SUFFIX`, in `plugin.sh`: oshbx mounts the volume `<sandbox>-SUFFIX` at DIR, read-write.
  DIR gives an absolute path without blanks or quotes, and SUFFIX a name of letters, digits, `.`,
  `_` and `-`. oshbx makes it together with the sandbox, and it lasts longer than the sandbox.
- `oshbx_mount VOLUME DIR [ro]`: oshbx mounts VOLUME at DIR,
  readonly with `ro`. oshbx makes a missing volume when it makes the sandbox.

A volume that oshbx makes gets the labels OpenShell asks of a volume that a sandbox may mount.
One that a plugin persists belongs to the user of the image, so that the agent can write in it.
A mounted one keeps its owner.

The volumes of the synced directories come from oshbx itself: `<sandbox>-checkout` for the checkout of the project,
and `<sandbox>-checkout.<plugin>.<id>` for each extra checkout. oshbx refuses the suffix `checkout`,
and every suffix that starts with `checkout.`, to an agent or a plugin.
Each sandbox gets these volumes anew, so that nothing of a former checkout remains in them,
and `oshbx discard` of a sandbox that no longer exists removes them.
`oshbx prune --volumes` alone removes the volumes of the agents and plugins.

The volumes come to OpenShell via a volume-capable driver plugin, such as `plugins/docker`,
which needs `allow_driver_config = true` in the gateway.

A changed set of volumes, like a changed image or a changed policy, replaces the sandbox at its next start,
after its pull.
A synced directory the sandbox doesn't mount yet does the same,
and one that oshbx no longer syncs leaves the sandbox as it stands.

## Writing a plugin

An agent or a plugin takes the form of a directory in `agents/` or `plugins/` of the configuration folder,
or a link to one.
`oshbx plugins enable` makes the link for a bundled one.
The smallest plugins, `plugins/skills` and `plugins/pass`, belong to the repository of oshbx.

| File               | What it holds                                                                                          |
| ------------------ | -------------------------------------------------------------------------------------------------- |
| `plugin.sh`        | Required for agents. Optional for plugins that have `image/`, `network.yaml`, `sandbox.sh` or `profile.yaml` |
| `sandbox.sh`       | Functions that run in the sandbox, in POSIX sh                                                    |
| `image/Dockerfile` | A layer on the base image                                                                          |
| `network.yaml`     | The network rules the tool needs                                                                   |
| `profile.yaml`     | A provider profile of OpenShell, which `oshbx setup` reads with the profiles of the folder. It makes a plugin alone |
| `README.md`        | What the agent or the plugin adds                                                                  |

The rules:

- The name of the directory gives the name of the agent or plugin: a lowercase letter, then lowercase letters,
  digits and `-`.
  No agent has the name of a command, nor the name `sync`:
  the lock of a session of it would match the lock of every sync.
  A plugin doesn't take the name of an enabled agent: oshbx finds the directory and the hooks of each by name.
  It stops and prints both directories.
- Functions and globals start with that name, with `-` as `_`, as `skills_push_clean`.
- A hook takes the form of a function named `<name>_<hook>`.
- Each command but `oshbx ls`, `oshbx halt` and `oshbx plugins` sources `plugin.sh`.
  It loads in little time, and sourcing it has no side effects.
- A hook that fails ends the command, as a failed command would.
  What must not stop a session warns, and returns 0.
- Plugins share one shell with the core and with each other, without isolation.
  A global with the wrong name breaks another plugin, or the core.

The declarations, called from `plugin.sh` while oshbx sources it:

| Declaration                    | What it declares                                                                     |
| ------------------------------ | ------------------------------------------------------------------------------------ |
| `oshbx_agent CMD [ARG...]`     | What a session of the agent runs in the sandbox. An agent calls it once, a plugin never |
| `oshbx_driver [COMPUTE_DRIVER]` | Declares this plugin as the compute driver. One that names it gets the driver hooks of oshbx, which a hook of the plugin may replace |
| `oshbx_persist DIR SUFFIX`     | A volume `<sandbox>-SUFFIX` at DIR, read-write: its contents last longer than the sandbox |
| `oshbx_mount VOLUME DIR [ro]`  | The named volume at DIR, readonly with `ro`                                        |

Driver plugins may also define optional `<name>_driver_*` hooks: `driver_preflight`, `driver_image_build`,
`driver_image_stale`, `driver_image_id`, `driver_image_run`, `driver_image_cleanup`, `driver_image_prune`,
`driver_volumes_prepare`, `driver_volumes_rm_synced`, `driver_volumes_rm_orphans`, `driver_volumes_leftover`,
`driver_marker_fragment`, `driver_create_args`.
`lib/oshbx/compute_driver.sh` provides them to a plugin that declares its compute driver.

The hooks. oshbx calls each one that a plugin defines, the agents first and then the plugins, each in name order.

- `setup_pre` runs in `oshbx setup`, before the profiles.
- `setup_post` runs in `oshbx setup`, after the profiles and before the stamp that marks them as set up.
- For each credential of a profile, oshbx calls `secret` until a hook gives it.
- `diagnose` runs in `oshbx diagnose`, after the checks of the core.
- `session_pre` runs at the start of a session and before any build or push.
  The agent of the session comes first and then the plugins. before any build or push.
- `push_clean` runs for every agent and plugin after the upload of the project, and before any `push_post`.
- `push_post` runs for every agent and plugin after every `push_clean`.
- `push_all_post` runs at the end, after the upload of the project and of every extra checkout.
- `checkouts` runs before a push, a rebuild and a session, and names the extra checkouts of the plugin.
- `image_built` runs once for each build of the image, on the final image.

oshbx reads the output of these hooks and does more than run them:

| Hook            | What oshbx reads                                                                                                      |
| --------------- | --------------------------------------------------------------------------------------------------------------------- |
| `secret NAME`   | The value of the credential NAME, one line. Exit 0 with the value, 1 when the hook doesn't give it, 2 after printing the reason for the missing credential, which ends the setup with that text. `PROFILE_ID` names the profile asked about |
| `checkouts`     | One line per extra checkout: `id<TAB>host directory<TAB>sandbox directory`. Exit 0                                    |
| `diagnose`      | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command. Follow it with `|| DIAG_FAILED=1` |

`sandbox.sh` holds functions named `oshbx_<command>`, in POSIX sh, and no other code that runs:
oshbx sends its text on every call of `rsh`, with the fragments of the others and the part of the core.
The agent of a session runs in a login shell, so the PATH that `/etc/profile.d` sets applies to it.

A hook can read these variables:

| Name                              | What it holds                                                                  |
| --------------------------------- | --------------------------------------------------------------------------- |
| `SANDBOX_NAME`                    | The sandbox                                                                 |
| `TOP`                             | The top level of the repository, on the host                                |
| `TARGET`                          | Its directory in the sandbox                                                |
| `PREFIX`                          | The directory of the session, inside the repository                         |
| `CMD`                             | The command: `session`, `push`, `pull`, `stop`, `rebuild`, `discard`, `prune`, `setup` or `diagnose` |
| `AGENT`                           | The agent of a session. Empty for every other command                       |
| `STATE`, `STATE_DIR`              | The state file of the checkout that oshbx syncs, and its folder                  |
| `WORK`                            | The scratch directory, once `work_dir` ran                                  |
| `CHECKOUTS`                       | The extra checkouts of the push, the rebuild, and the session                |
| `PROFILE_ID`                      | The profile whose credential the hook gives                                   |
| `IMAGE`                           | The final image of the chain                                                |
| `INPUTS`                          | The hash of what goes into the image, in `image_built`                           |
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
| `oshbx_runs [CMD]`                   | Runs CMD, by default the plugin, as `CMD --version` in the final image with no network, and stops oshbx when it doesn't run |
| `oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` | Puts the entries named of the host directory HOSTDIR, or the whole directory, into `SANDBOXDIR/NAME` in the sandbox, links followed. Returns 1 when that fails |
| `cp_follow SRC NAME STAGE`           | Puts the entry NAME of the host directory SRC, or the whole directory when NAME equals `.`, into the existing directory STAGE. It follows links |
| `log TEXT`                           | Prints `==> TEXT`                                                                     |
| `clean`                              | Strips control characters from what it reads: use it for what the sandbox prints       |
| `osx ARGS...`                        | The `openshell` command, with nothing on its input, and no lock handed on                   |
| `die TEXT...`                        | Prints the error and ends the command                                                  |

## Limits

- Linux on x86_64 or aarch64, with the tools of GNU or of busybox, and macOS on Apple Silicon.
  The tests leave other hosts out.
- One image for the machine.
  Turning an agent or a plugin with a layer on or off builds the image again, for every repository.
- A session that joins doesn't push: what changed on the host comes to the sandbox when a session starts that pushes.
- The agents on a sandbox lack isolation from each other, and so do the plugins.
- A command waits for a sync lock for up to a minute, then gives up.
- A submodule arrives in the sandbox as a plain directory, without its `.git`.
  An agent can't commit inside it there: edits below it come back uncommitted.
- The agent can delete the files of a synced directory, though it can't move the directory.
- Gitignored paths stay unsynced, apart from those that a push sends with `--with` or `oshbx.with`.
- The sandbox stops when the last command or session ends.
