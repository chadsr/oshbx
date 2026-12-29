# Troubleshooting

When oshbx fails, its error message says what to do next.
This page collects the common messages, keyed by the words they print.
Run `oshbx diagnose` when the problem isn't here.

## Before the first session

| You see | What to do |
| --- | --- |
| `ERROR: <name> is a harness that is off: run 'oshbx plugins enable <name>'` | Run the command that it names. |
| `no harness is on: run 'oshbx plugins enable <name>'` | Turn a harness on with the command that it names. |
| `two harnesses or more are on and config names none: <names>` | Choose one with `oshbx plugins harness default NAME`. |
| `ERROR: oshbx needs bash 4.4 or newer` | Install a newer bash. On macOS, run `brew install bash flock jq`, and keep the bash of Homebrew first on `PATH`. |
| `openshell CLI not found` | Install [OpenShell](https://docs.nvidia.com/openshell/latest/about/installation). |
| `the OpenShell gateway does not answer` | Start the gateway of OpenShell, then run `oshbx diagnose`. The [installation guides of OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) cover the gateway. The [page of OpenShell on the gateway](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/overview) gives the commands that check it. |
| `ERROR: missing pass entry openshell/<NAME> (profile <id>)` | Run `pass insert openshell/<NAME>`, then `oshbx setup`. |
| `run 'oshbx setup': …`, or `provider <id> not found: run 'oshbx setup'` | Run `oshbx setup`. The change takes effect when oshbx replaces the sandbox. |

## The sandbox doesn't start

| You see | What to do |
| --- | --- |
| `docker not found`, or `podman not found` | Install it, or turn on the other driver. |
| `no compute driver plugin is on and config sets neither from= nor template=` | Turn one on: `oshbx plugins enable docker`, or `oshbx plugins enable podman`. |
| `two driver plugins are on: <a> and <b> both hold a driver line` | Turn one off: `oshbx plugins disable <a>`. |
| `the gateway runs <driver>, and plugins/<name> is for <driver>` | Set `compute_driver` in `gateway.toml` to the driver of the plugin, or switch plugins as the message says. The [installation guides of OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) say how to check the file and to restart the gateway. |
| `NOTE: <plugin> mounts a volume, and that needs allow_driver_config = true` | Set `allow_driver_config = true` in `gateway.toml`, or turn the plugin off. See [Volumes](configuration.md#volumes). The [installation guides of OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) say how to check the file and to restart the gateway. |
| `ERROR: sandbox <name> does not start` | Run `oshbx diagnose` to see what fails. Before each start, oshbx makes the directory that OpenShell keeps for the sandbox under `$XDG_RUNTIME_DIR/os-s`, which a reboot removes. |
| `not joining: … a session of <harness> runs on <name>` | End the session that runs, then start yours again. A session that joins never rebuilds the image nor replaces the sandbox. |

## The session and its pull

| You see | What to do |
| --- | --- |
| `ERROR: not pushing: a session of <harness> runs on <name>. Only oshbx pull runs alongside a session.` | Wait for the session to end, or run `oshbx pull <dir>` meanwhile. oshbx refuses `oshbx stop`, `oshbx rebuild` and `oshbx discard` the same way. |
| `<n> to resolve; git status shows them. oshbx refuses to pull, push or start until then:` | Resolve the conflicts as [Conflicts](conflicts.md) shows, then run `oshbx pull <dir>`. |
| `ERROR: the work is still in sandbox <name>: retry with 'oshbx pull <dir>'` | Run it. The changes stay in the sandbox until you do. |
| `ERROR: nothing was applied: the sandbox is at <sha>, not on top of <sha>` | The sandbox diverged from the pushed commit. Run `oshbx pull --force <dir>` to merge anyway, or `oshbx discard <dir>` to drop its work. |
| `ERROR: nothing was applied: …` | The pull refused to write. Fix what the message names, then run `oshbx pull <dir>` again. |
| `ERROR: another oshbx command has held this repository's sync lock for a minute` | Wait for that command to end, then try again. |
| `WARNING: what <name> holds at <dir> is not saved: the last copy stays.` | The save of a directory failed. Run `oshbx pull <dir>` again and read the warning. See [Saved state](configuration.md#saved-state). |
| An agent asks you to log in again, or doesn't remember the last session | Its state didn't come back. oshbx saves the state of an agent at the end of a pull, and says when it couldn't. See [Saved state](configuration.md#saved-state). |
| Stopped sandboxes accumulate | Run `oshbx prune`. It keeps any sandbox with unsynced work, and names it. Add `--state` to remove the saved state too. |
| `ERROR: cannot read sandbox <name>` | The gateway doesn't answer. Start it, then run `oshbx diagnose`. The [page of OpenShell on the gateway](https://docs.nvidia.com/openshell/latest/how-it-works/gateways/overview) gives the commands that check it. |
| `ERROR: <name>:<path> is gone: its unsynced changes are lost`, or `ERROR: cannot start <name> to push into it` | Run `oshbx <dir>` in the repository, which makes the sandbox again. |
| The agent says that a host is blocked | OpenShell drafts a rule from each blocked connection. The [guide to a first agent of OpenShell](https://docs.nvidia.com/openshell/latest/about/run-your-first-agent) shows how to review the rule and to approve it. A host that the agent needs every time goes in [the network rules of a plugin](writing-a-plugin.md#network-rules). The [policy advisor of OpenShell](https://docs.nvidia.com/openshell/latest/how-it-works/policies/advisor) lets the agent propose a rule itself. |

## The repository

| You see | What to do |
| --- | --- |
| `ERROR: not a git repository: <dir>` | Run oshbx from a directory of a git repository. |
| `ERROR: no commits in <dir>: run 'git commit --allow-empty -m init' first` | Run that. |
| `ERROR: shallow clone <dir>: run 'git fetch --unshallow' first` | Run that. |
| `ERROR: core.autocrlf is on in <dir>` | Run `git config core.autocrlf false`. |
| `ERROR: refusing to sandbox '<dir>' (run oshbx from a directory of a project)` | Don't run oshbx in your home directory or in `/`. |
| `the sandbox <name> belongs to <repo>, not to <dir>: rename one of the two directories` | Rename one. |

## A pull that refuses to write

Before oshbx writes anything, the pull refuses and gives the path and the way out:

- A path that a sparse checkout leaves out here.

- An ignored file in the way of one that the sandbox added.

- A file that the sandbox made under a submodule without a checkout here.

- A directory that the sandbox made a file of, while it still holds files that the merge doesn't delete.

Fix what the message names, then run `oshbx pull <dir>` again.

## Other limits of a pull

The [limits of push and pull](sync.md#limits) cover the rest: a clean filter, a shallow clone, `core.autocrlf`,
and an object format that differs.
