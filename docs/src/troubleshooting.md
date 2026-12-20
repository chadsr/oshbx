# Troubleshooting

Error messages print their own recovery step.

## Common problems

| Problem | Fix |
| --- | --- |
| Unresolved pull conflicts | Resolve them as [Conflicts](conflicts.md) shows, then run `oshbx pull <dir>` |
| The sandbox diverged from the pushed commit | Run `oshbx pull --force <dir>` to merge anyway, or `oshbx discard <dir>` to drop it |
| The pull at the end of a session failed | The changes stay in the sandbox. Run `oshbx pull <dir>` to retry. |
| oshbx refuses a command while another session is open | Wait for the session to exit, or run `oshbx pull <dir>` alongside it |
| A provider profile changed | Run `oshbx setup` |
| A session stops and says `run 'oshbx setup'` | Run `oshbx setup`. The change takes effect when oshbx replaces the sandbox. |
| `oshbx push` says the sandbox is missing | Run `oshbx <dir>`, which makes it |
| Stopped sandboxes accumulate | Run `oshbx prune`. It keeps any sandbox with unsynced work, and names it. Add `--state` to remove the saved state too. |
| An agent logs in again, or its history is gone | Run `oshbx pull <dir>` and read what it warns. oshbx saves the state of an agent at the end of a pull, and says when it couldn't. See [Saved state](configuration.md#saved-state) |
| A session fails and names `allow_driver_config` | A plugin mounts a volume. Set `allow_driver_config = true` in `gateway.toml`, or turn that plugin off. See [Volumes](configuration.md#volumes) |
| `oshbx ls` stops with an error | The gateway doesn't answer. Check the gateway of OpenShell, then run `oshbx diagnose`. |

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
