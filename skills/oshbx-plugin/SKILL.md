---
name: oshbx-plugin
description: Write a plugin for oshbx, the sandbox for coding agents. Use when a user asks for a plugin that brings a tool or an agent into the sandbox, or for a change to a plugin with a drop-in. Not for setting oshbx up.
---

# Writing a plugin

A plugin is a directory under `~/.config/oshbx/plugins/<name>/`, or a link to a directory elsewhere.
A `plugin.conf` alone makes a plugin, and a directory with none of the six files below is no plugin.
The name of the directory gives the name of the plugin: a lowercase letter, then lowercase letters, digits, and `-`.
No plugin is called `harness`, `credential`, `enable`, `disable`, `wants` or `default`, the words of `oshbx plugins`.
No plugin that starts sessions has the name of a command of oshbx, nor the name `sync`.
Prefix every function and global with `<name>_`, since plugins share one shell with the core and with each other.

oshbx tells the group of a plugin from two lines alone, read with `grep` and never sourced.
A `harness CMD` line of `plugin.conf` makes it a plugin that starts sessions.
A function `<name>_credential()` in `plugin.sh` makes it a credential plugin.
Every other plugin is of no group.
Write `_` for each `-` of the name in a function, as `my_tool_setup_pre` for `my-tool`.

| File | What it holds |
| --- | --- |
| `plugin.conf` | The declarations, one `KEY VALUE...` a line. Data that oshbx reads and never sources |
| `plugin.sh` | The hooks, in bash. A plugin without it doesn't run code of its own on the host |
| `sandbox.sh` | Functions that run in the sandbox, in POSIX sh |
| `image/Dockerfile` | A layer on the base image |
| `network.yaml` | The network rules the tool needs. A drop-in line `network` alone leaves it out |
| `profile.yaml` | A provider profile of OpenShell, with an `id:` and its variables under `env_vars:`, which `oshbx setup` reads. Keep `stable_placeholder: true` on each credential |
| `README.md` | What the plugin adds. oshbx reads it nowhere |

## The conf

`plugin.conf` has one declaration a line, as `KEY VALUE...`.
A line that starts with `#`, after blanks, is a comment.
Elsewhere `#` is a character of the value, and quotes never group words.

| Key | What it declares | What oshbx refuses |
| --- | --- | --- |
| `description TEXT...` | One line, printed first by `oshbx plugins wants NAME`. A line of a drop-in replaces it | A second line in one file |
| `harness CMD [ARG...]` | What a session of the plugin runs in the sandbox | A second line in one file |
| `driver NAME` | The plugin as the compute driver `NAME` | A second line in one file. A name other than a lowercase letter, then lowercase letters, digits, and `-`. A plugin that starts sessions |
| `persist DIR` | A directory of the sandbox whose content lasts longer than the sandbox, saved as an archive at each pull | A path that isn't canonical. A directory outside `/sandbox`, or `/sandbox` itself |
| `cache DIR` | Like `persist`, for what a tool installs. The archive is for one platform alone | The same as `persist` |
| `mount VOLUME DIR [ro]` | The named volume at `DIR`, readonly with `ro`. It needs a driver plugin | A form other than two words, or three with `ro`. A volume name other than a letter or digit, then letters, digits, `.`, `_`, and `-` |
| `copy HOSTDIR SANDBOXDIR [ENTRY...]` | At each push, the entries `ENTRY...` of the host directory `HOSTDIR`, or the whole directory, copied into `SANDBOXDIR` | A source outside the home directory, or in a refused one. An `ENTRY` with a slash, `.` or `..` |
| `credential VAR PATH` | At `oshbx setup`, the one line of the host file `PATH` is the value of the credential `VAR`. No credential plugin is asked for it | A file outside the home directory, or in a refused one. A file that is there and is no regular file |
| `clean FN` | Before the copies of a push, `oshbx_FN` runs in the sandbox | An `FN` other than the name of the plugin, or that name, `_` and more. A function that the sandbox files don't define |
| `after_push FN [ARG...]` | After the copies of a push, `oshbx_FN` runs there with `ARG...` | The same as `clean` |
| `check_image CMD` | After a build, `CMD --version` runs in the final image with no network. A failure stops oshbx | Two words |
| `instruct TEXT...` | A line a plugin that starts sessions tells its agent | `'''` or a control character other than a tab |
| `diagnose URL [TEXT...]` | In `oshbx diagnose`, a check that `URL` answers an HTTP request. `TEXT...` is the remedy | A URL other than `http` or `https` at a literal address that is loopback, private, link-local, or unique-local |

oshbx refuses these too, and each refusal stops it before anything runs:

- A key it doesn't know, or a key alone on a line of a `plugin.conf`.
- A path of `persist`, `cache`, `copy` and `mount` with a blank, a quote, or a control character.
  A path with a `.` or `..` segment, or one that ends in a slash, is refused the same way.
- A directory that two plugins keep, or that one plugin persists and caches.
- A directory that contains, or is in, one that a plugin persists, caches, or mounts.
- A source of `copy` outside the home directory, or inside it at `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.password-store`,
  the configuration folders of OpenShell and of oshbx, and the state folder of oshbx,
  with a directory that contains one.
- More than one plugin with a `driver` line on.

The error gives the plugin, the file and the line, and ends with `oshbx plugins disable NAME`.
`oshbx plugins wants NAME` refuses a line the same way, with status 1.

A value expands `$NAME`, `${NAME}` and `${NAME:-default}`, with a `~` at the start of the value and of the default.
A variable that isn't set makes the value empty, and `$$` is a literal `$`.
Any other `$`, as in `$(...)` or `${NAME%x}`, stops oshbx before anything runs.
The variables of a hook, as `$TARGET`, expand in the arguments of `after_push` alone.

## Hooks

A hook is a function `<name>_<hook>` in `plugin.sh`. oshbx calls the hooks of every plugin that is on as one list,
the bundled plugins first and those of the configuration folder after.

| Hook | When it runs |
| --- | --- |
| `setup_pre` | In `oshbx setup`, before the profiles |
| `setup_post` | In `oshbx setup`, after the profiles and before the stamp that marks them as set up |
| `credential` | For each credential of a profile, by the default credential plugin alone |
| `diagnose` | In `oshbx diagnose`, after the checks of the core. The `diagnose URL` lines follow it |
| `session_pre` | At the start of a session, before any build or push. The plugin that starts the session comes first |
| `push_clean` | For every plugin after the upload of the project. Its `clean` lines follow it |
| `push_post` | For every plugin after every `push_clean`. Its `copy` lines and then its `after_push` lines follow it |
| `push_all_post` | At the end, after the upload of the project and of every extra checkout |
| `checkouts` | Before a push, a rebuild and a session. It lists the extra checkouts of the plugin |
| `image_built` | Once for each build of the image, on the final image. Its `check_image` lines follow it |

A hook that fails ends the command, and the error says which plugin and which hook.
A failing `checkouts` hook warns, and its checkouts are not synced.

| Output oshbx reads | What it takes from it |
| --- | --- |
| `credential NAME` | One line that isn't empty. Exit 0 gives the value, exit 1 means the plugin has none, and exit 2 means it couldn't read the value and said why. `PROFILE_ID` is the id of the profile |
| `checkouts` | One line per extra checkout, `id<TAB>host directory<TAB>sandbox directory`. The sandbox directory is directly below `/sandbox/`, and the host directory contains a git repository |
| `diagnose` | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command. Follow it with `\|\| DIAG_FAILED=1` |

A process a hook starts inherits the locks of oshbx on descriptors 7 and 9, unless the hook closes them.
A plugin with a `driver` line may replace a driver hook, as `<name>_driver_image_build`. oshbx provides the rest.

| Variable | What it says |
| --- | --- |
| `SANDBOX_NAME`, `TOP`, `TARGET`, `PREFIX` | The sandbox, the top level of the repository on the host, its directory in the sandbox, and the directory of the session relative to `TOP`, empty at the top |
| `CMD`, `HARNESS`, `STATE`, `STATE_DIR`, `WORK`, `CHECKOUTS` | The word oshbx ran with, as `push` or `session`, the plugin that starts the session (empty otherwise), the state file of the checkout and its folder, the scratch directory once `work_dir` ran, and the extra checkouts |
| `PROFILE_ID`, `IMAGE`, `INPUTS`, `COMPUTE_DRIVER` | The profile whose credential is asked about, the final image, the hash of what goes into it in `image_built`, and the name a driver plugin names |
| `OSHBX_CFG`, `OPENSHELL_CFG`, `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR` | The configuration folders of oshbx and OpenShell, the plugin whose hook runs, and its directory |

A hook may call these helpers, and no other function of the core:

| Helper | What it does |
| --- | --- |
| `sx [--] CMD [ARG...]` | Runs a command in the sandbox, without a login shell |
| `rsh CMD [ARG...]` | Runs `oshbx_CMD` of the `sandbox.sh` files in the sandbox |
| `work_dir` | Makes the scratch directory, in `WORK` |
| `oshbx_runs [CMD]` | Runs `CMD --version` in the final image with no network, and stops oshbx when it doesn't run. By default `CMD` is the plugin |
| `oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` | Puts the entries named of the host directory, or the whole directory, into `SANDBOXDIR/NAME` in the sandbox. Returns 1 when that fails |
| `cp_follow SRC NAME STAGE` | Puts the entry `NAME` of the host directory `SRC`, or the whole directory when `NAME` is `.`, into the existing directory `STAGE` |
| `log TEXT` | Prints `==> TEXT` |
| `clean` | Strips control characters from what it reads. Use it for what the sandbox prints |
| `osx ARGS...` | The `openshell` command, with an empty input |
| `die TEXT...` | Prints the error and ends the command |

`sandbox.sh` is POSIX sh that defines functions `oshbx_<name>_*` and runs nothing while it's read.
`clean FN` runs `oshbx_FN` in the sandbox before the copies of a push, and `after_push FN [ARG...]` runs it after them.
When `clean` fails, oshbx stops the push.
When `after_push` fails, oshbx warns and goes on.

### A layer

`image/Dockerfile` starts with `ARG BASE` and `FROM ${BASE}`, then adds the tool and nothing else.

- oshbx builds the chain as one `Dockerfile` and one build.
  Keep `ARG BASE` and `FROM ${BASE}` as they are.
  The other stages of the layer and its files stay apart from those of the other layers.
- `ADD`, a `COPY` in JSON form, `${BASE}` outside its `FROM ${BASE}` line, or no such line stops oshbx before the build.
- Pin every image by its digest, in `FROM` and in `COPY --from=`.
- A layer that runs commands starts with `USER root` and ends with `USER 1000`.
- Choose a binary for the libc of the base, which `/etc/os-release` says.
- Keep the files of the layer under `/usr`, `/etc` or `/sandbox`, which a sandbox may read.

oshbx checks the final image before it uses it: `git --version`, the `image_built` hooks, and the `check_image` lines.
The layer of each bundled plugin that starts sessions delivers the `instruct` lines to its agent.
When every plugin that starts sessions lacks a layer, the agent never sees the lines.

### A network fragment

Write in `network.yaml` the entries that go under `network_policies:` in a policy of OpenShell, each entry at column 0:

```yaml
mine_api:
  name: API of the tool
  endpoints: [{host: api.example.com, port: 443, protocol: rest, access: read-write, enforcement: enforce}]
  binaries: [{path: /usr/local/bin/mine}]
```

Each key appears once across all the fragments together, and no fragment has `network_middlewares:`.
A fragment leaves `read_only` alone. oshbx lints each fragment alone with `openshell policy lint` and gives the one
that fails, then the assembled policy, before a build.

### Drop-ins

A released plugin changes with a drop-in and never with an edit.
The drop-in directory is `plugins/<name>.d/` beside the plugin, and its files apply to that plugin alone, in name order.

A drop-in ends in `.conf` (conf lines), `.sh` (sandbox functions), `.plugin.sh` (host hooks) or `.yaml` (network rules).
In it, `image/` is a layer after the plugin's, `profile.yaml` the profile in its place, and anything else stops oshbx.
A drop-in directory turns nothing on.
A `*.conf` drop-in has no `harness` or `driver` line.
A key that may repeat, alone on a line, resets it: every line of that key read before is dropped.
`persist`, `cache`, `mount`, `copy` and `credential` may be reset, and `instruct` and `diagnose` too.
`clean`, `after_push` and `check_image` alone stop oshbx.

## One plugin in full

The smallest plugin that starts sessions and keeps something:

```conf
# ~/.config/oshbx/plugins/notes/plugin.conf
description Notes of the repository, as its agent keeps them
harness notes --sandbox
persist /sandbox/.local/share/notes
copy ~/.config/notes /sandbox/.config/notes config.toml
instruct Keep the notes under /sandbox/.local/share/notes.
check_image notes
```

A line of the user's goes into a drop-in, as `instruct Ask before you delete a note.` in `plugins/notes.d/10-more.conf`.

## The checks, in order

1. `oshbx plugins wants NAME` prints the wants of the plugin, and refuses a bad conf with status 1.
   Run it and show its output to the user.
2. `oshbx plugins enable NAME` belongs to the user, who answers its question, for the drop-ins of a bundled plugin too.
   It runs with the rights of the user, and `--yes` fits a script or a request of the user alone.
3. `oshbx diagnose` checks the host, the gateway, the profiles, and the plugins.
   A plugin with a `profile.yaml` reaches OpenShell with `oshbx setup`.
4. With a layer, `oshbx rebuild DIR` builds the image again without the cache.
5. `oshbx push DIR` sends the working tree and runs the hooks of a push.

oshbx records what it showed the user under `<state>/trust/NAME`, or `NAME.d` for the drop-ins of a bundled plugin.
When a file of the plugin changes after that, the next command stops before anything of the plugins runs.
The user runs `oshbx plugins enable NAME` again, or `oshbx plugins disable NAME`.
