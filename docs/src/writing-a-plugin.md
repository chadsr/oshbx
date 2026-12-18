# Writing a plugin

An agent or a plugin is a directory in `agents/` or `plugins/` of the configuration folder, or a link to one.
`oshbx plugins enable` makes the link for a bundled one.
The smallest ones, `plugins/skills` and `plugins/pass`, belong to the repository of oshbx.

## Anatomy

| File | What it holds |
| --- | --- |
| `plugin.sh` | Required for agents. Optional for plugins that have `image/`, `network.yaml`, `sandbox.sh`, or `profile.yaml` |
| `sandbox.sh` | Functions that run in the sandbox, in POSIX sh |
| `image/Dockerfile` | A layer on the base image |
| `network.yaml` | The network rules the tool needs |
| `profile.yaml` | A provider profile of OpenShell, which `oshbx setup` reads with the profiles of the folder. It makes a plugin alone. |
| `README.md` | What the agent or the plugin adds |

## Rules

- The name of the directory gives the name of the agent or plugin.
  It starts with a lowercase letter, then lowercase letters, digits, and `-`.

- No agent has the name of a command, nor the name `sync`.
  The lock of a session of it would match the lock of every sync.

- A plugin doesn't take the name of an enabled agent.
  The command finds the directory and the hooks of each by name.
  It stops and prints both directories.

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

oshbx calls each hook that a plugin defines, the agents first and then the plugins, each in name order.

| Hook | When it runs |
| --- | --- |
| `setup_pre` | In `oshbx setup`, before the profiles |
| `setup_post` | In `oshbx setup`, after the profiles and before the stamp that marks them as set up |
| `secret` | For each credential of a profile, until a hook gives it |
| `diagnose` | In `oshbx diagnose`, after the checks of the core |
| `session_pre` | At the start of a session, before any build or push. The agent of the session comes first. |
| `push_clean` | For every agent and plugin after the upload of the project, and before any `push_post` |
| `push_post` | For every agent and plugin after every `push_clean` |
| `push_all_post` | At the end, after the upload of the project and of every extra checkout |
| `checkouts` | Before a push, a rebuild, and a session. It lists the extra checkouts of the plugin. |
| `image_built` | Once for each build of the image, on the final image |

oshbx reads the output of three hooks and does more than run them:

| Hook | What oshbx reads |
| --- | --- |
| `secret NAME` | The value of the credential `NAME`, one line. Exit 0 with the value, 1 when the hook doesn't give it, and 2 after printing the reason for the missing credential, which ends the setup with that text. `PROFILE_ID` names the profile asked about. |
| `checkouts` | One line per extra checkout: `id<TAB>host directory<TAB>sandbox directory`. Exit 0. |
| `diagnose` | Lines `ok NAME` or `FAIL NAME: what to do`, which `link NAME REMEDY CMD...` prints for a command. Follow it with `\|\| DIAG_FAILED=1`. |

A plugin that declares its compute driver may define optional `<name>_driver_*` hooks too:

- `driver_preflight`, `driver_marker_fragment`, `driver_create_args`

- `driver_image_build`, `driver_image_stale`, `driver_image_id`, `driver_image_run`

- `driver_image_cleanup`, `driver_image_prune`, `driver_volumes_prepare`, `driver_volumes_rm_synced`

- `driver_volumes_rm_orphans`, `driver_volumes_leftover`

`lib/oshbx/compute_driver.sh` provides them to a plugin that declares its compute driver.

`sandbox.sh` holds functions named `oshbx_<command>`, in POSIX sh, and no other code that runs.
It sends the text on every call of `rsh`, with the fragments of the others and the part of the core.
The agent of a session runs in a login shell, so the `PATH` that `/etc/profile.d` sets applies to it.

## Declarations

Call these from `plugin.sh`, while oshbx sources it:

| Declaration | What it declares |
| --- | --- |
| `oshbx_agent CMD [ARG...]` | What a session of the agent runs in the sandbox. An agent calls it once, and a plugin never. |
| `oshbx_driver [COMPUTE_DRIVER]` | This plugin as the compute driver. A plugin that names it gets the driver hooks of oshbx, which a hook of the plugin may replace. |
| `oshbx_persist DIR SUFFIX` | A volume `<sandbox>-SUFFIX` at `DIR`, read-write. Its contents last longer than the sandbox. |
| `oshbx_mount VOLUME DIR [ro]` | The named volume at `DIR`, readonly with `ro` |

## Variables

A hook can read these variables:

| Name | What it holds |
| --- | --- |
| `SANDBOX_NAME` | The sandbox |
| `TOP` | The top level of the repository, on the host |
| `TARGET` | Its directory in the sandbox |
| `PREFIX` | The directory of the session, inside the repository |
| `CMD` | The command: `session`, `push`, `pull`, `stop`, `rebuild`, `discard`, `prune`, `setup`, or `diagnose` |
| `AGENT` | The agent of a session. Empty for every other command. |
| `STATE`, `STATE_DIR` | The state file of the checkout that oshbx syncs, and its folder |
| `WORK` | The scratch directory, once `work_dir` ran |
| `CHECKOUTS` | The extra checkouts of the push, the rebuild, and the session |
| `PROFILE_ID` | The profile whose credential the hook gives |
| `IMAGE` | The final image of the chain |
| `INPUTS` | The hash of what goes into the image, in `image_built` |
| `OSHBX_CFG`, `OPENSHELL_CFG` | The configuration folders of oshbx and of OpenShell |
| `OSHBX_PLUGIN`, `OSHBX_PLUGIN_DIR` | The agent or plugin whose hook runs, and its directory |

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

`image/Dockerfile`, in the directory of an agent or a plugin, starts with:

```dockerfile
ARG BASE
FROM ${BASE}
```

Then it adds only the tool.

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

## Network rules

The policy of a sandbox has two halves.

`bases/<name>/policy.yaml` holds the half that doesn't change with the enabled agents and plugins.
It has the rules of the file system and the rest, and no network rules.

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

- The directories of the volumes that oshbx mounts readonly go into `read_only` of the base policy.
  The base policy writes that list on one line, and a fragment leaves it alone.

oshbx checks the assembled policy, and lints it with `openshell policy lint`, before it builds anything.

## Volumes

A volume keeps what must last longer than a sandbox, or brings in what exists already.
`oshbx_persist DIR SUFFIX` in `plugin.sh` mounts the volume `<sandbox>-SUFFIX` at `DIR`, read-write.
`DIR` gives an absolute path without blanks or quotes, and `SUFFIX` a name of letters, digits, `.`, `_`, and `-`.
That volume comes with the sandbox, and it lasts longer than the sandbox.
`oshbx_mount VOLUME DIR [ro]` mounts `VOLUME` at `DIR`, readonly with `ro`.
It makes a missing volume when it makes the sandbox.

A volume that oshbx makes gets the labels OpenShell asks of a volume that a sandbox may mount.
One that a plugin persists belongs to the user of the image, so that the agent can write in it.
A mounted one keeps its owner.

The volumes of the synced directories come from oshbx itself.
The checkout of the project gets `<sandbox>-checkout`, and each extra checkout gets `<sandbox>-checkout.<plugin>.<id>`.
The suffix `checkout` goes to no agent or plugin, nor does any suffix that starts with `checkout.`.
Each sandbox gets these volumes anew, so that nothing of a former checkout remains in them.
`oshbx discard` of a sandbox that no longer exists removes them.
`oshbx prune --volumes` alone removes the volumes of the agents and plugins.

The volumes come to OpenShell via a volume-capable driver plugin, such as `plugins/docker`.
That plugin needs `allow_driver_config = true` in the gateway.

A changed set of volumes, like a changed image or policy, replaces the sandbox at its next start, after its pull.
A synced directory that the sandbox doesn't mount yet does the same.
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
  It gets a volume of its own, mounted there, so the agent can't move it.

- No other checkout names the same sandbox directory.

- The host directory contains a git repository.

A hook that fails, or a line that fails a check, produces a warning: oshbx leaves that checkout out.

oshbx pushes an extra checkout after the project, and pulls it together with the project.
The `push_clean` and `push_post` hooks don't run for it.
`push_all_post` runs at the end, once oshbx has pushed everything.
It keeps its state in `<sandbox>.<plugin>-<id>.env`.

A store that a plugin declares while its sandbox exists changes the volumes.
The command fixes the volumes of a sandbox when it creates it.
For that reason it builds the sandbox anew at its next start, after its pull.
