# Writing a plugin

A plugin is a directory in `plugins/` of the configuration folder.
Links to a directory elsewhere work too.
A directory with a `plugin.conf` is enough: the conf says what the plugin mounts, keeps, copies and checks.
`plugin.sh` is needed for hooks alone, code oshbx runs on the host.
Turn your plugin on with `oshbx plugins enable NAME`.
It shows what the plugin needs from you.
It asks you to confirm it, since a plugin of your own runs with your rights.
A directory in `plugins/` alone is off.
The smallest ones, `plugins/skills` and `plugins/pass`, belong to the repository of oshbx and make good examples.

## Anatomy

A plugin has at least one of the six files in it.
A directory with none of them is no plugin, and oshbx stops when it finds one that is on.

| File | What it holds |
| --- | --- |
| `plugin.conf` | The declarations, one `KEY VALUE...` a line. Data that oshbx reads and never sources. |
| `plugin.sh` | The hooks of the plugin, in bash. Optional: a plugin without it doesn't run code of its own on the host. |
| `sandbox.sh` | Functions that run in the sandbox, in POSIX sh |
| `image/Dockerfile` | A layer on the base image |
| `network.yaml` | The network rules the tool needs |
| `profile.yaml` | A provider profile of OpenShell, which `oshbx setup` reads with the profiles of the folder. Keep `stable_placeholder: true` on each credential: a key that `oshbx setup` replaces then comes to the agents that run |
| `README.md` | What the plugin adds. oshbx reads it nowhere, so a change to it asks for no new trust. |

A directory named `<name>.d` beside the plugins is a [drop-in directory](#drop-ins), and no plugin.

## An example

A plugin of your own can be a directory with a `plugin.conf` alone, when it doesn't need a hook.
This one starts sessions of a tool named `notes`:

```conf
description Notes of the repository, as its agent keeps them
harness notes --sandbox
persist /sandbox/.local/share/notes
copy ~/.config/notes /sandbox/.config/notes config.toml
instruct Keep the notes under /sandbox/.local/share/notes.
check_image notes
```

`oshbx plugins enable notes` shows these lines,
and `oshbx plugins` then lists `notes` among the plugins that start sessions.
A line of yours goes into a drop-in, `plugins/notes.d/10-more.conf`:

```conf
instruct Ask before you delete a note.
```

`oshbx plugins` then says of `notes` that it has `1 drop-in`.
Both files change together the next time you agree to trust the plugin.

## Rules

- The name of the directory gives the name of the plugin.
  It starts with a lowercase letter, then lowercase letters, digits, and `-`.

- No plugin has the name of a group, `harness` or `credential`, nor of a word of `oshbx plugins`: `enable`, `disable`,
  `wants` and `default`.
  All are words of that command.

- No plugin that starts sessions has the name of a command, nor the name `sync`.
  The lock of a session of it would match the lock of every sync.

- oshbx tells the group of a plugin from two lines alone, read with `grep` and never sourced.
  A `harness CMD` line of `plugin.conf` makes it a plugin that starts sessions.
  A line of `plugin.sh` that defines `<name>_credential()` makes it a credential plugin.
  Every other plugin is of no group.

- A hook takes the form of a function named `<name>_<hook>`.

- Each command but `oshbx ls`, `oshbx halt`, `oshbx plugins`, `oshbx help`,
  `oshbx --version` and `oshbx completion` reads `plugin.conf` and sources `plugin.sh`.
  Sourcing it defines functions and does nothing else.

- A hook that fails ends the command, as a failed command would, and the error says which plugin and which hook.
  What must not stop a session warns, and returns 0.

> [!CAUTION]
> Plugins share one shell with the core, and with each other.
> A plugin can break another plugin or the core with a global of the same name.
> The core doesn't isolate plugins from each other.
> Prefix every function and global with `<name>_`, as `skills_push_clean`.
> A plugin without `plugin.sh` has no code of its own on the host.
> Its `driver` line makes the host run a command, and its layer builds on the daemon of the host, and that is all.

## Hooks

oshbx calls the hooks of every plugin that is on as one list.
The bundled plugins come first and those of the configuration folder after, in name order within each group.
For each plugin, its hook runs, then the lines of its conf that belong to the same phase.

| Hook | When it runs |
| --- | --- |
| `setup_pre` | In `oshbx setup`, before the profiles |
| `setup_post` | In `oshbx setup`, after the profiles and before the stamp that marks them as set up |
| `credential` | For each credential of a profile, by the default credential plugin alone |
| `diagnose` | In `oshbx diagnose`, after the checks of the core. The `diagnose URL` lines of the conf follow it. |
| `session_pre` | At the start of a session, before any build or push. The plugin that starts the session comes first. |
| `push_clean` | For every plugin after the upload of the project, and before any `push_post`. Its `clean` lines follow it. |
| `push_post` | For every plugin after every `push_clean`. Its `copy` lines and then its `after_push` lines follow it. |
| `push_all_post` | At the end, after the upload of the project and of every extra checkout |
| `checkouts` | Before a push, a rebuild, and a session. It lists the extra checkouts of the plugin. |
| `image_built` | Once for each build of the image, on the final image. Its `check_image` lines follow it. |

While one runs, `OSHBX_PLUGIN` and `OSHBX_PLUGIN_DIR` name the plugin it belongs to.

oshbx reads the output of three hooks and does more than run them:

| Hook | What oshbx reads |
| --- | --- |
| `credential NAME` | The value of the credential `NAME`, one line that isn't empty. Exit 0 gives the value. Exit 1 means the plugin has no value. Exit 2 means it couldn't read the value and said why in what it printed. Any other status stops the setup, and the error gives the plugin, the credential and the profile. `PROFILE_ID` is the id of the profile asked about. |
| `checkouts` | One line per extra checkout: `id<TAB>host directory<TAB>sandbox directory`. Exit 0. |
| `diagnose` | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command. Follow it with `\|\| DIAG_FAILED=1`. |

A plugin whose conf has a `driver` line may define optional `<name>_driver_*` hooks too:

- `driver_preflight`, `driver_marker_fragment`, `driver_create_args`

- `driver_image_build`, `driver_image_stale`, `driver_image_id`, `driver_image_run`

- `driver_image_cleanup`, `driver_image_prune`, `driver_volumes_prepare`

`lib/oshbx/compute_driver.sh` provides them to a plugin with a `driver` line, and a hook of the plugin replaces one.
Of what a plugin declares, a driver hook deals with the volumes of `mount` lines alone.
The checkouts and the directories a plugin keeps are plain directories of the sandbox.

### The lock descriptors

The hooks run in the shell of oshbx.
It holds the sync lock on file descriptor 7 and the lock of a session on descriptor 9.
A process a hook starts inherits both unless the hook closes them.
The hook closes them for a process that keeps running after the command, as `daemon 7>&- 9>&- &` does.

## The conf

`plugin.conf` has one declaration a line, as `KEY VALUE...`.
The file has no format line and no version line.
A line whose first character other than a blank is `#` is a comment, and a blank line is nothing.
Elsewhere `#` is a character of the value: `instruct Ask in #dev before you change a build file` keeps the `#dev`.

| Key | What it declares |
| --- | --- |
| `description TEXT...` | One line, shown by `oshbx plugins` and by the completion of the shell. At most once. |
| `harness CMD [ARG...]` | What a session of the plugin runs in the sandbox. It makes the plugin one that starts sessions. At most once. |
| `driver NAME` | The plugin as the compute driver `NAME`. At most one plugin with a `driver` line is on. |
| `persist DIR` | A directory of the sandbox whose content lasts longer than the sandbox, saved as an archive at each pull |
| `cache DIR` | Like `persist`, for what a tool installs. The archive is for one platform alone, and a sandbox that lacks it starts without a warning that stops anything |
| `mount VOLUME DIR [ro]` | The named volume at `DIR`, readonly with `ro`. It needs a driver plugin. |
| `copy HOSTDIR SANDBOXDIR [ENTRY...]` | At each push, the entries `ENTRY...` of the host directory `HOSTDIR`, or the whole directory, copied into `SANDBOXDIR` |
| `credential VAR PATH` | At `oshbx setup`, the one line of the host file `PATH` is the value of the credential `VAR`. That value comes without a credential plugin |
| `clean FN` | Before the copies of a push, `oshbx_FN` of the `sandbox.sh` of the plugin runs in the sandbox |
| `after_push FN [ARG...]` | After the copies of a push, `oshbx_FN` runs there with `ARG...` |
| `check_image CMD` | After a build, `CMD --version` runs in the final image with no network. A failure stops oshbx. |
| `instruct TEXT...` | A line a plugin that starts sessions tells its agent |
| `diagnose URL [TEXT...]` | In `oshbx diagnose`, a check that `URL` answers an HTTP request. `TEXT...` is the remedy when it doesn't. |

A key that may repeat runs its lines in the order of the files.
First comes the conf of the plugin, then its `*.conf` drop-ins in name order.

### Values the conf expands

Before oshbx uses a value, it expands `$NAME`, `${NAME}` and `${NAME:-default}`. oshbx leaves every other form as it is.
A `~` expands at the start of the value,
at the start of the path of a `credential` line and at the start of the default.
A variable that isn't set makes the value empty, as the shell does.
`$$` is a literal `$`.
A quote and a backtick are characters of the value, and quotes never group words:
`copy "~/.config/mine" /sandbox/mine` stops oshbx, which says that a value isn't quoted.
A `$` in another form, as `$(...)` or `${NAME%x}`,
stops oshbx before anything runs. oshbx prints the value and says what it can't expand.

The variables of the expansion are those of the shell of oshbx when it loads the plugins.
`$TARGET` and the other variables of a hook are set later.
They expand at one place alone: the arguments of `after_push`, which oshbx expands when the line runs.
There `$TARGET` is the directory of the repository in the sandbox.

### Refusals of the conf

Each refusal stops oshbx before anything runs.
The error gives the plugin, the file and the line, and ends with `oshbx plugins disable NAME`.

- A key oshbx doesn't know.
  `oshbx plugins disable NAME` runs with a refused conf, so the plugin can be turned off.

- A missing value or an extra word.
  A key alone on a line is a missing value in a `plugin.conf`.
  `mount VOLUME DIR rw` stops oshbx, which prints the form `mount VOLUME DIR [ro]`.

- Two `description`, `harness` or `driver` lines in one file. oshbx prints both lines.

- A `driver` name that isn't a lowercase letter, then lowercase letters, digits and `-`.

- Plugins with a `driver` line, when more than one is on: oshbx prints both names with the command to turn one off.

- A plugin that starts sessions that has a `driver` line.

- A path of `persist`, `cache`, `copy` and `mount` that isn't absolute and canonical after the expansion.
  Canonical means every segment is a name, and the path doesn't end in a slash.
  An `ENTRY` of `copy` is a name alone: no slash, `.` or `..`.

- A directory that a plugin persists or caches outside `/sandbox`, or `/sandbox` itself.
  The same directory persisted and cached, by one plugin or two, is refused too.
  A directory that contains, or sits in, one that a plugin persists,
  caches or mounts is refused as well. oshbx prints the lines.

- A source of `copy` that isn't a directory below your home directory, after the expansion.
  The home directory itself is refused, and so are `~/.ssh`, `~/.gnupg`, `~/.aws` and `~/.password-store`.
  The configuration folder of OpenShell or of oshbx is refused too, as is the folder of the state of oshbx.
  Any directory that contains one of them is refused as well. oshbx follows a link in the path before it checks,
  and prints what it refuses, naming the source.

- A file of `credential` outside your home directory, after the expansion, or one that is there and is no regular file.
  The refused places are those of `copy`, and a link is followed the same way.

- A `clean` or `after_push` line whose `FN` isn't the plugin's name, or that name, `_` and more.
  Also such a line when no function `oshbx_FN` of that name is in the `sandbox.sh` of the plugin or in a `*.sh` drop-in.

- A `diagnose URL` that isn't `http` or `https` at an address that is loopback, private, link-local or unique-local.
  The check talks to the host alone, never to a machine on the internet.

- An `instruct` text that holds `'''` or a control character other than a tab.

## Commands in the sandbox

`clean FN` and `after_push FN [ARG...]` name a function `oshbx_FN` of the `sandbox.sh` of the plugin,
or of a `*.sh` drop-in of its drop-in directory.
The conf of `mise` holds `after_push mise $TARGET`,
and `oshbx_mise /sandbox/repo` runs in the sandbox after the upload of each push.
The plugin of the example removes a stale copy of its notes before every copy, then writes a mark after them:

```conf
clean notes_clean
after_push notes_notes $TARGET
```

When `clean` fails, oshbx stops the push.
The error says to run the command again, or `oshbx plugins disable NAME`.
When `after_push` fails, oshbx prints what the sandbox said, warns, and goes on.

## A diagnose URL

`diagnose URL [TEXT...]` adds a check to `oshbx diagnose`, after the checks of the core and the `diagnose` hooks.
The check sends an HTTP request to the URL.
A response gives the line `ok NAME`.
No response gives `FAIL NAME: TEXT...` with the way to turn the plugin off, and the exit status is 1.
The plugin of the example checks a service of the host:

```conf
diagnose http://127.0.0.1:8811/health nothing answers on port 8811 of the host: start the service
```

The URL is `http` or `https` at an address that is loopback, private, link-local or unique-local.
The check talks to the host alone, never to a machine on the internet.

## Drop-ins

A change of yours to a bundled plugin, or to a plugin you follow from elsewhere, goes into a drop-in directory.
That is `plugins/<name>.d/` in the configuration folder, beside the plugin.
A base extends the same way, with `bases/<base>.d/`, as [A base of your own](configuration.md#a-base-of-your-own) says.
Its files apply to that plugin alone, after its own files.
They apply in name order.
Nobody edits the directory of a plugin someone else releases.

| Drop-in | What it holds |
| --- | --- |
| `*.conf` | Lines in the grammar of `plugin.conf`. A line adds to those of the conf. |
| `*.sh` | Functions for the sandbox, in POSIX sh, sent after the `sandbox.sh` of the plugin. A function defined again replaces the one before. |
| `*.plugin.sh` | Hooks of the host, in bash, read right after the `plugin.sh` of the plugin. A hook defined again replaces the one before. |
| `*.yaml` | Network rules, added after those of the `network.yaml` of the plugin. |
| `image/` | A layer with a `Dockerfile`, built right after the [layer](#a-layer) of the plugin. |
| `profile.yaml` | The profile of the plugin in place of its own. oshbx reads it whole and merges nothing. |

A drop-in ends in `.conf`, `.sh`, `.yaml` or `.plugin.sh`, or is a directory `image` or a file `profile.yaml`.
A name that starts with `.` or `#`, or ends with `~`, is nothing.
Anything else in the directory stops oshbx, which gives the plugin, the directory and the file.
A drop-in directory turns nothing on, and does nothing for a plugin that is off.
A directory `<name>.d` whose name is no plugin makes oshbx warn once, with the fix:
rename it to `<plugin>.d` or remove it.

### A conf drop-in

A `*.conf` drop-in never changes what the plugin is.
It has no `harness` or `driver` line, and oshbx stops on one,
since a plugin that starts sessions is a plugin of its own.
A `description` line replaces the one of the conf.
A key that may repeat, alone on a line, resets it: every line of that key read before is dropped.
`network` alone resets the network rules of the plugin, as [Network rules](#network-rules) says.
`persist`, `cache`, `mount`, `copy`, `credential`, `instruct` and `diagnose` may be reset.
`clean`, `after_push` and `check_image` alone stop oshbx, which says to write the line to run instead.
A plugin that replaces it whole changes what a plugin runs.
Every refusal of the conf applies to a drop-in, and the error gives the drop-in.

```text
plugins/docker-mcp.d/10-no-mount.conf     mount
plugins/docker-mcp.d/20-tools.yaml        (network rules)
plugins/docker-mcp.d/30-token.plugin.sh   docker_mcp_session_pre() { ... }
plugins/docker-mcp.d/image/Dockerfile     (a layer)
plugins/docker-mcp.d/profile.yaml         (the profile, in place of the plugin's)
plugins/claude.d/10-notes.conf            instruct Keep notes under /sandbox/notes
```

A `*.sh` drop-in follows the rule of `sandbox.sh`:
POSIX sh that defines functions `oshbx_<name>_*` and nothing that runs while it's read. oshbx checks each with `sh -n`
while the plugins load, and a syntax error stops oshbx, which gives the plugin, the drop-in and what `sh` said.

A `*.plugin.sh` drop-in follows the rule of `plugin.sh`:
bash that defines the hooks of the plugin and nothing that runs while it's read. oshbx reads it right
after the `plugin.sh` of the plugin, in name order, and a hook defined again replaces the one before.
It checks each with `bash -n` while the plugins load, and a syntax error stops oshbx the same way.

A `profile.yaml` in a drop-in directory replaces the profile of the plugin,
and gives one to a plugin that has none. oshbx reads it whole and merges nothing, since it cuts no YAML.
It stops following the profile of the plugin: when a new release changes that one, compare it with yours.

## A copy of the host

`copy HOSTDIR SANDBOXDIR [ENTRY...]` copies the entries `ENTRY...` of the host directory `HOSTDIR`, following links,
into `SANDBOXDIR`, and every entry of `HOSTDIR` when none is named.
It runs in the place of `push_post`, after every clean-up of every plugin.
Without `HOSTDIR`, oshbx warns that the sandbox runs without it and goes on,
and `oshbx diagnose` prints a note that says the same.

## A credential from a file

`credential VAR PATH` gives a credential without a credential plugin: at `oshbx setup`,
the one line of the host file `PATH` is the value of `VAR`.
No credential plugin is asked for it, and the setup works without one on.
Where the plugins that are on name `VAR` in more than one line, the first in load order counts.
A file that isn't there or is empty is no value.
The setup then goes on for an optional credential, as when a plugin gives none.
For any other it stops.
A file with more than one line, or one that oshbx can't read, stops the setup.
The error prints the credential and the file.

## Variables

A hook can read these variables:

| Name | What it holds |
| --- | --- |
| `SANDBOX_NAME` | The sandbox |
| `TOP` | The top level of the repository, on the host |
| `TARGET` | Its directory in the sandbox |
| `PREFIX` | The directory of the session, inside the repository |
| `CMD` | The command: `session`, `push`, `pull`, `stop`, `rebuild`, `discard`, `prune`, `setup`, or `diagnose` |
| `HARNESS` | The plugin that starts the session. Empty for every other command. |
| `STATE`, `STATE_DIR` | The state file of the checkout that oshbx syncs, and its folder |
| `WORK` | The scratch directory, once `work_dir` ran |
| `CHECKOUTS` | The extra checkouts of the push, the rebuild, and the session |
| `PROFILE_ID` | The profile whose credential the hook gives |
| `IMAGE` | The final image of the chain |
| `INPUTS` | The hash of what goes into the image, in `image_built` |
| `COMPUTE_DRIVER` | The name a driver plugin names, in its driver hooks |
| `OSHBX_CFG`, `OPENSHELL_CFG` | The configuration folders of oshbx and of OpenShell |
| `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR` | The plugin whose hook runs, and its directory |

## Helpers

A hook may call these, and no other function of the core:

| Helper | What it does |
| --- | --- |
| `sx [--] CMD [ARG...]` | Runs a command in the sandbox, without a login shell |
| `rsh CMD [ARG...]` | Runs `oshbx_CMD` of the `sandbox.sh` files in the sandbox |
| `work_dir` | Makes the scratch directory, in `WORK` |
| `oshbx_runs [CMD]` | Runs `CMD`, by default the plugin, as `CMD --version` in the final image with no network, and stops oshbx when it doesn't run |
| `oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` | Puts the entries named of the host directory `HOSTDIR`, or the whole directory, into `SANDBOXDIR/NAME` in the sandbox, links followed. Returns 1 when that fails. |
| `cp_follow SRC NAME STAGE` | Puts the entry `NAME` of the host directory `SRC`, or the whole directory when `NAME` equals `.`, into the existing directory `STAGE`. It follows links. |
| `log TEXT` | Prints `==> TEXT` |
| `clean` | Strips control characters from what it reads. Use it for what the sandbox prints. |
| `osx ARGS...` | The `openshell` command, with an empty input, and without a lock handed on |
| `die TEXT...` | Prints the error and ends the command, when the hook isn't captured |

`up` and `down` upload and download, and are helpers of the core alone.

## A layer

`image/Dockerfile`, in the directory of a plugin, starts with:

```dockerfile
ARG BASE
FROM ${BASE}
```

Then it adds the tool and nothing else.

oshbx builds the whole chain as one `Dockerfile` and one build.
It replaces `FROM ${BASE}` with the stage of the layer before it.
The other stages of a layer get the prefix `layer-<i>-`, and so does what refers to them.
The files of its `COPY` lines are read from the directory of the layer.
Layers can share the names of stages and of files.

oshbx stops before the build on each of these forms, with the file, the line and what to write instead:

- `ADD`

- a `COPY` in JSON form

- `${BASE}` outside its `FROM ${BASE}` line

- no `FROM ${BASE}` line

- Pin every image by its digest, in `FROM` and in `COPY --from=`.
  The lint of the repository refuses one without.

- A layer that runs commands starts with `USER root` and ends with `USER 1000`.

- Choose a binary of one libc, or the build fails and gives the base that has no binary.
  The base comes from `/etc/os-release`.

- Keep the files of the layer under `/usr`, `/etc`, or `/sandbox`.
  The policy of the base lets a sandbox read nothing else outside its home.
  The `openspec` plugin installs under `/usr/local` for that reason.

- Check the tool with a `check_image CMD` line in the conf.
  It runs `CMD --version` in the image with no network, and stops oshbx when that fails.
  A hook of the plugin may do the same with `oshbx_runs`.

The layers stack in load order.
The bundled plugins come first and those of the configuration folder after, in name order within each group.
Before it uses the final image, oshbx checks it.
Its user must have a fixed uid.
`git --version` and the `check_image` lines run in one container of the image, without network access,
and then the `image_built` hooks.
When a check fails, oshbx removes the tag, and the next `oshbx` builds the image again.

A plugin can add a rule that makes a plugin that starts sessions ask you before the agent runs a command.
Its layer copies one file for each into the directory of the rules that ask:
`/etc/claude-code/managed-settings.d/` for [claude](plugins/claude.md), `/etc/codex/ask/` for [codex](plugins/codex.md),
and `/etc/opencode/ask/` for [opencode](plugins/opencode.md).
The page of each says what goes in its file, and how the layer makes the agent apply it.
The [github](plugins/github.md) plugin shows a layer that does it for the three.

### Instruction lines

`instruct TEXT...` adds a line to what a plugin
that starts sessions tells its agent. oshbx gathers the lines of every plugin that is on, in load order,
each under a heading with the plugin's name.
All of it goes into one file, `oshbx-instructions.md`.
The layer of each bundled plugin that starts sessions delivers the file to its agent, after the text of oshbx:

- OpenCode lists `/etc/opencode/oshbx-instructions.md` in the `instructions` of `opencode.jsonc`.
- Claude Code reads it at the end of `/etc/claude-code/CLAUDE.md`.
- Codex reads it at the end of the text embedded in `/etc/codex/requirements.toml`.

A layer of another plugin can't deliver the lines,
since the file is written into the layers of the plugins that start sessions alone.
When every plugin that starts sessions lacks a layer,
the agent never sees the lines. oshbx warns about it and names two places for them.
One is the file of that agent on the host, the other a drop-in with `instruct` alone that ends them.

## Network rules

The policy of a sandbox has two halves.

`bases/<name>/policy.yaml` holds the half that doesn't change with the plugins that are on.
It has the rules of the file system and the rest, and no network rules.

Each `network.yaml`, in the directory of a plugin, holds the network rules that its tool needs.
Write them as the entries that go under `network_policies:` in a policy of OpenShell, each entry at column 0:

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
It starts from the base and then adds the entries of every plugin that is on, in load order.
The rules of a fragment:

- Each entry starts at column 0 with its key. oshbx indents it under `network_policies:`.

- Each key appears once, across all the fragments together.

- No `network_middlewares:` in a fragment.

- The directories of the volumes that oshbx mounts readonly go into `read_only` of the base policy.
  The base policy writes that list on one line, and a fragment leaves it alone.

oshbx lints each fragment alone with `openshell policy lint` and gives the one that fails.
It lints the assembled policy too, before it builds anything.

### Network rules of your own

A `*.yaml` drop-in of a plugin adds entries after those of its `network.yaml`. oshbx doesn't read YAML
and merges nothing: a drop-in adds whole entries, each with a key of its own.
To change an entry of the plugin, drop the ones it comes with and add a copy of the ones you want.
A drop-in `mise.d/10-reset.conf` with the line `network` alone drops the rules of the `network.yaml` of `mise`,
and `mise.d/20-mine.yaml` then holds the entries you keep, whose keys start with `mise_`.

## Volumes and saved state

`persist DIR` declares a directory of the sandbox whose content must last longer than the sandbox.
`DIR` is a plain directory of the sandbox under `/sandbox`,
which the agent can move or remove. oshbx saves it as an archive on the machine at the end of each pull
that started the sandbox.
A new sandbox gets it back.
`cache DIR` declares the same for what a tool installs.
Its archive is for the platform of the sandbox alone, and a sandbox that can't get it back starts without it,
with a warning.
[Saved state](configuration.md#saved-state) says where the archives are, what becomes of links,
what a failed save or restore does, and which command removes them.

The sandbox needs `tar` and `zstd` to save a directory.
Without one, the save fails with a message that says so and gives two ways out.
Add it to the image of the sandbox, or end what the plugin keeps with a drop-in that holds `persist` alone.

`mount VOLUME DIR [ro]` mounts `VOLUME` at `DIR`, readonly with `ro`.
It makes a missing volume when it makes the sandbox.
A volume that oshbx makes gets the labels OpenShell asks of a volume that a sandbox may mount.
One that exists already keeps its owner.

The volumes come to OpenShell as the configuration of its compute driver, via a driver plugin, such as `plugins/docker`.
For that, the gateway needs `allow_driver_config = true`, which [Volumes](configuration.md#volumes) explains.

A changed set of volumes, like a changed image or policy, replaces the sandbox at its next start, after its pull.
A synced directory that the sandbox doesn't hold yet doesn't replace it: the next push sends that checkout in.
One that oshbx no longer syncs leaves the sandbox as it stands.

## Extra checkouts

A plugin can bring a second repository into the sandbox, synced like the project: an extra checkout.
Its `checkouts` hook prints one line per checkout, with three fields separated by tabs.
An id comes first, then the directory on the host, and the directory in the sandbox:

```text
store-abc123	/home/me/stores/abc123	/sandbox/store-abc123
```

oshbx checks each line before it syncs anything:

- The id starts with a letter or a digit, then letters, digits, and `-`.

- The sandbox directory lies directly below `/sandbox/`, and doesn't overlap the project.
  It's a plain directory of the sandbox.
  The agent can move it or remove it.
  The next pull reports it as gone, and the next push puts the tree there again.

- No other checkout names the same sandbox directory.

- The host directory contains a git repository.

A hook that fails, or a line that fails a check, produces a warning: oshbx leaves that checkout out.

oshbx pushes an extra checkout after the project, and pulls it together with the project.
The `push_clean` and `push_post` hooks don't run for it.
`push_all_post` runs at the end, once oshbx has pushed everything.
It keeps its state in `<sandbox>.<plugin>-<id>.env`.

## Ownership

A plugin adds, and never edits a file another plugin owns.

- The directory of a plugin and every file it declares are its own: conf, hooks, layer, network rules and profile.

- The directory a volume is mounted at belongs to the plugin that mounts it.
  A directory that is kept or cached belongs to the plugin that declares it.
  No two plugins keep or mount a directory that contains the other's, and oshbx stops before anything runs when two do.

- A change of yours to a plugin someone else releases is a drop-in, which the plugin's own updates never touch.
  The other way is a plugin of your own, which adds beside it.
  When a plugin of yours has the name of a bundled one, it replaces it whole.

Turning a plugin off turns off everything it declares, from its hooks and its lines to its layer,
its network rules and its profile.
`oshbx plugins disable NAME` removes its provider from OpenShell too.
What it saved for the plugin stays, and comes back when the plugin is turned on again.

## Trust

A base of your own, `bases/<name>/`, builds without a question when `base=` names it.
Its drop-in directory builds without one too: oshbx asks for a plugin alone.

A bundled plugin is trusted with oshbx: it came with it.
Its drop-in directory isn't.
A drop-in may copy a directory of the host in, open a host and widen what an agent may call.
When `oshbx plugins enable NAME` finds drop-ins there,
it shows their lines and asks `Trust the drop-ins of NAME? [y/N]`, and records them under `<state>/trust/NAME.d`,
as it records a plugin of the configuration folder.
When one of them changes, the next command stops, as for a plugin.
After oshbx was updated, a plugin with drop-ins that is on asks once.

A plugin of the configuration folder is your own or someone else's, and it runs with your rights.
For that reason `oshbx plugins enable NAME` shows what it asks for, its wants,
and asks `Turn NAME on? [y/N]` before it writes `config`.
The wants are the lines of its conf and its conf drop-ins.
One line per file follows for its profile with its network rules and for its layer with its functions for the sandbox.
A `driver` line counts as one, and `host code` does too when it has a `plugin.sh`.
`oshbx plugins wants NAME...` prints them for any plugin, on or off, and asks nothing.

oshbx records what it showed you, with a hash of every file of the plugin that it reads, under `<state>/trust/NAME`.
When one of those files changes, the next command stops before anything of the plugins runs.
It gives the plugin, prints the lines added or removed since you trusted it,
and says to run `oshbx plugins enable NAME` again, or `oshbx plugins disable NAME`.
A `README.md` counts for nothing there, since oshbx reads it nowhere.
A copy of the configuration folder on another machine asks once for each plugin of the folder that is on.

For a script, `oshbx plugins enable --yes NAME...` asks nothing.
Where no one can answer, the answer is no, and oshbx names that command.
