# Writing a plugin

A plugin is a directory in `plugins/` of the configuration folder.
Links to a directory elsewhere work too.
A harness, the plugin that runs an agent, is a plugin that calls `oshbx_harness`.
Turn your plugin on with `oshbx plugins enable NAME`, as you would a bundled one.
A directory in `plugins/` alone is off.
The smallest ones, `plugins/skills` and `plugins/pass`, belong to the repository of oshbx.

## Anatomy

| File | What it holds |
| --- | --- |
| `plugin.sh` | Required for a harness. Optional for a plugin that has `image/`, `network.yaml`, `sandbox.sh`, or `profile.yaml` |
| `sandbox.sh` | Functions that run in the sandbox, in POSIX sh |
| `image/Dockerfile` | A layer on the base image |
| `network.yaml` | The network rules the tool needs |
| `profile.yaml` | A provider profile of OpenShell, which `oshbx setup` reads with the profiles of the folder. It makes a plugin alone. |
| `README.md` | What the plugin adds |

## Rules

- The name of the directory gives the name of the plugin.
  It starts with a lowercase letter, then lowercase letters, digits, and `-`.

- No plugin has the name of a group, `harness` or `credential`.
  Both are words of `oshbx plugins`.

- No harness has the name of a command, nor the name `sync`.
  The lock of a session of it would match the lock of every sync.

- oshbx reads `plugin.sh` with `grep`, without sourcing it.
  A line that calls `oshbx_harness` makes a plugin a harness,
  and a line that defines `<name>_credential()` makes it a credential plugin.

- A hook takes the form of a function named `<name>_<hook>`.

- Each command but `oshbx ls`, `oshbx halt`, and `oshbx plugins` sources `plugin.sh`.
  It loads in little time, and sourcing it has no side effects.

- A hook that fails ends the command, as a failed command would.
  What must not stop a session warns, and returns 0.

> [!CAUTION]
> Plugins share one shell with the core, and with each other.
> A plugin can break another plugin or the core with a global of the same name.
> The core doesn't isolate them.
> Prefix every function and global with `<name>_`, as `skills_push_clean`.

## Hooks

oshbx calls the hooks of every plugin in name order.

| Hook | When it runs |
| --- | --- |
| `setup_pre` | In `oshbx setup`, before the profiles |
| `setup_post` | In `oshbx setup`, after the profiles and before the stamp that marks them as set up |
| `credential` | For each credential of a profile, by the default credential plugin |
| `diagnose` | In `oshbx diagnose`, after the checks of the core |
| `session_pre` | At the start of a session, before any build or push. The harness of the session comes first. |
| `push_clean` | For every plugin after the upload of the project, and before any `push_post` |
| `push_post` | For every plugin after every `push_clean` |
| `push_all_post` | At the end, after the upload of the project and of every extra checkout |
| `checkouts` | Before a push, a rebuild, and a session. It lists the extra checkouts of the plugin. |
| `image_built` | Once for each build of the image, on the final image |

oshbx reads the output of three hooks and does more than run them:

| Hook | What oshbx reads |
| --- | --- |
| `credential NAME` | The value of the credential `NAME`, one line. Exit 0 with the value, 1 when the plugin gives none, which stops the setup, and 2 after printing the reason for the missing credential, which ends the setup with that text. `PROFILE_ID` names the profile asked about. |
| `checkouts` | One line per extra checkout: `id<TAB>host directory<TAB>sandbox directory`. Exit 0. |
| `diagnose` | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command. Follow it with `\|\| DIAG_FAILED=1`. |

A plugin that declares its compute driver may define optional `<name>_driver_*` hooks too:

- `driver_preflight`, `driver_marker_fragment`, `driver_create_args`

- `driver_image_build`, `driver_image_stale`, `driver_image_id`, `driver_image_run`

- `driver_image_cleanup`, `driver_image_prune`, `driver_volumes_prepare`

`lib/oshbx/compute_driver.sh` provides them to a plugin that declares its compute driver.
Of what a plugin declares, a driver hook deals with the volumes of `oshbx_mount` alone:
the checkouts and the persisted directories are plain directories of the sandbox.

`sandbox.sh` holds functions named `oshbx_<command>`, in POSIX sh, and no other code that runs.
It sends the text on every call of `rsh`, with the fragments of the others and the part of the core.
The harness of a session runs in a login shell, so the `PATH` that `/etc/profile.d` sets applies to it.

## Declarations

Call these from `plugin.sh`, while oshbx sources it:

| Declaration | What it declares |
| --- | --- |
| `oshbx_harness CMD [ARG...]` | What a session of the harness runs in the sandbox. A harness calls it once, at the start of a line of its `plugin.sh`. |
| `oshbx_driver [COMPUTE_DRIVER]` | This plugin as the compute driver. A plugin that names it gets the driver hooks of oshbx, which a hook of the plugin may replace. |
| `oshbx_persist DIR` | A directory of the sandbox whose content lasts longer than the sandbox. oshbx saves it on the machine at the end of a pull that started the sandbox, and a new sandbox gets it back. `DIR` is a plain directory of the sandbox |
| `oshbx_mount VOLUME DIR [ro]` | The named volume at `DIR`, readonly with `ro`. It needs a driver plugin |

## Variables

A hook can read these variables:

| Name | What it holds |
| --- | --- |
| `SANDBOX_NAME` | The sandbox |
| `TOP` | The top level of the repository, on the host |
| `TARGET` | Its directory in the sandbox |
| `PREFIX` | The directory of the session, inside the repository |
| `CMD` | The command: `session`, `push`, `pull`, `stop`, `rebuild`, `discard`, `prune`, `setup`, or `diagnose` |
| `HARNESS` | The harness of a session. Empty for every other command. |
| `STATE`, `STATE_DIR` | The state file of the checkout that oshbx syncs, and its folder |
| `WORK` | The scratch directory, once `work_dir` ran |
| `CHECKOUTS` | The extra checkouts of the push, the rebuild, and the session |
| `PROFILE_ID` | The profile whose credential the hook gives |
| `IMAGE` | The final image of the chain |
| `INPUTS` | The hash of what goes into the image, in `image_built` |
| `OSHBX_CFG`, `OPENSHELL_CFG` | The configuration folders of oshbx and of OpenShell |
| `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR` | The plugin whose hook runs, and its directory |

## Helpers

| Helper | What it does |
| --- | --- |
| `sx [--] CMD [ARG...]` | Runs a command in the sandbox, without a login shell |
| `rsh CMD [ARG...]` | Runs `oshbx_CMD` of `sandbox.sh` in the sandbox |
| `up SRC PARENT [--no-git-ignore]` | Uploads the file or directory `SRC` of the host into the sandbox directory `PARENT` |
| `down SRC DST` | Downloads `SRC` of the sandbox to `DST` on the host |
| `work_dir` | Makes the scratch directory, in `WORK` |
| `oshbx_runs [CMD]` | Runs `CMD`, by default the plugin, as `CMD --version` in the final image with no network, and stops oshbx when it doesn't run |
| `oshbx_copy_in HOSTDIR NAME SANDBOXDIR [ENTRY...]` | Puts the entries named of the host directory `HOSTDIR`, or the whole directory, into `SANDBOXDIR/NAME` in the sandbox, links followed. Returns 1 when that fails. |
| `cp_follow SRC NAME STAGE` | Puts the entry `NAME` of the host directory `SRC`, or the whole directory when `NAME` equals `.`, into the existing directory `STAGE`. It follows links. |
| `log TEXT` | Prints `==> TEXT` |
| `clean` | Strips control characters from what it reads. Use it for what the sandbox prints. |
| `osx ARGS...` | The `openshell` command, with an empty input, and without a lock handed on |
| `die TEXT...` | Prints the error and ends the command |

## A layer

`image/Dockerfile`, in the directory of a plugin, starts with:

```dockerfile
ARG BASE
FROM ${BASE}
```

Then it adds the tool and nothing else.

- Pin every image by its digest, in `FROM` and in `COPY --from=`.
  The lint of the repository refuses one without.

- A layer that runs commands starts with `USER root` and ends with `USER 1000`.

- Choose a binary of one libc, or the build fails and gives the base that has no binary.
  The base comes from `/etc/os-release`.

- Keep the files of the layer under `/usr`, `/etc`, or `/sandbox`.
  The policy of the base lets a sandbox read nothing else outside its home.
  The `openspec` plugin installs under `/usr/local` for that reason.

- Check the tool in an `image_built` hook, with `oshbx_runs`.
  It runs `<plugin> --version` in the image with no network, and stops oshbx when that fails.

Before it uses the final image, oshbx checks it.
Its user must have a fixed uid, `git --version` must run without network access, and the `image_built` hooks must pass.
When a check fails, oshbx removes the tag, and the next `oshbx` builds the image again.

A plugin can add a rule that makes a harness ask you before the agent runs a command.
Its layer copies one file for each harness into the directory of the rules that ask:
`/etc/claude-code/managed-settings.d/` for [claude](plugins/claude.md), `/etc/codex/ask/` for [codex](plugins/codex.md),
and `/etc/opencode/ask/` for [opencode](plugins/opencode.md).
The page of each says what goes in its file, and how the layer makes the harness apply it.
The [github](plugins/github.md) plugin shows a layer that does it for the three.

## Network rules

The policy of a sandbox has two halves.

`bases/<name>/policy.yaml` holds the half that doesn't change with the enabled plugins.
It has the rules of the file system and the rest, and no network rules.

Each `network.yaml`, in the directory of a plugin, holds the network rules that its tool needs.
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
It starts from the base and then adds the entries of every plugin, in name order.
The rules of a fragment:

- Each key appears once, across all the fragments together.

- No `network_middlewares:` in a fragment.

- The directories of the volumes that oshbx mounts readonly go into `read_only` of the base policy.
  The base policy writes that list on one line, and a fragment leaves it alone.

oshbx checks the assembled policy, and lints it with `openshell policy lint`, before it builds anything.

## Volumes and saved state

`oshbx_persist DIR` in `plugin.sh` declares a directory of the sandbox whose content must last longer than the sandbox.
`DIR` is an absolute path without blanks or quotes, and a plain directory of the sandbox,
which the agent can move or remove. oshbx saves it as plain files on the machine at the end of each pull
that started the sandbox.
[Saved state](configuration.md#saved-state) says what becomes of links, what a failed save or restore does,
and which command removes the copies.

`oshbx_mount VOLUME DIR [ro]` mounts `VOLUME` at `DIR`, readonly with `ro`.
It makes a missing volume when it makes the sandbox.
A volume that oshbx makes gets the labels OpenShell asks of a volume that a sandbox may mount,
and one that exists already keeps its owner.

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
