# Commands

## Commands on a repository

`dir` stands for a directory of a project, and defaults to the current one.

| Command | Action |
| --- | --- |
| `oshbx [dir]` | Start a session with the default agent |
| `oshbx <agent> [dir]` | Start a session with `<agent>` |
| `oshbx --with PATH [agent] [dir]` | Start a session and send the gitignored `PATH` |
| `oshbx push [dir]` | Push the working tree into the sandbox |
| `oshbx push --with PATH [dir]` | Push the working tree and the gitignored `PATH` |
| `oshbx pull [dir]` | Merge sandbox changes back into the working tree |
| `oshbx pull --force [dir]` | Pull even if the sandbox diverged from the pushed commit |
| `oshbx stop [dir]` | Pull, then stop the sandbox |
| `oshbx rebuild [dir]` | Rebuild the image and recreate the sandbox |
| `oshbx discard [dir]` | Remove the sandbox, keeping unpulled changes under a git ref |

`oshbx rebuild` builds the whole chain again without the cache.
It makes the sandbox anew, with the volumes of the extra checkouts, and it doesn't run an agent.

## Commands that take no directory

A word after one of these commands prints the usage.

| Command | Action |
| --- | --- |
| `oshbx setup` | Configure the OpenShell profiles and providers |
| `oshbx ls` | List the sandboxes of oshbx with the agents that have a session on them |
| `oshbx prune [--volumes]` | Delete stopped sandboxes without unsynced work |
| `oshbx halt` | Stop every sandbox without a session |
| `oshbx diagnose` | Check the host, the gateway, the profiles, and the configuration |
| `oshbx plugins` | List the bundled agents and plugins |
| `oshbx plugins enable NAME...` | Link bundled agents and plugins into the configuration folder |
| `oshbx plugins disable NAME...` | Remove that link alone |
| `oshbx completion bash\|zsh\|fish` | Print the completion script of that shell |
| `oshbx --version` | Print the version of oshbx |

## `oshbx setup`

`oshbx setup` gives the sandboxes their credentials.
A profile takes the form of a `*.yaml` in `~/.config/openshell/profiles/`.
It can also be the `profile.yaml` of an enabled plugin.
For each credential that a profile names, it asks every agent and plugin for the value.
Then it creates the provider of the profile with them, or updates it.
A value never stands on a command line.
The profile takes its credentials from `env_vars`, inline or as a block list, as `openshell profile export` writes them.

Run `oshbx setup` again after you replace a key.
It hands the new value to OpenShell, and sandboxes that run apply the update.

The command keeps a stamp of the profiles as they stood at setup.
A profile added or changed since stops the next session with `run 'oshbx setup'`, before it touches the sandbox.
The change takes effect when oshbx replaces the sandbox.

When two profiles have one `id`, the setup stops before it asks OpenShell for anything.
It prints the `id` and both files, and says how to keep one.

## `oshbx diagnose`

`oshbx diagnose` checks the `openshell` command, the gateway, the profiles, the providers, and the agents.
It checks too the driver or the sandbox source in use, `from=` or `template=`.
It verifies that the gateway runs the compute driver that the enabled plugin names.
Then it runs the `diagnose` hooks, where `plugins/docker` checks Docker and `oshbx-sandbox`.

## `oshbx ls` and `oshbx halt`

`oshbx ls` prints one line per sandbox of oshbx.
Each line shows the name of the sandbox, the top level of its checkout, and the agents with a session on it.
The command stops with an error when the gateway doesn't answer.

`oshbx halt` stops every sandbox of oshbx that no session uses.
OpenShell starts again every sandbox that ran when its gateway stopped.
For that reason, `oshbx halt` belongs in a script that runs at boot: a unit of systemd on Linux, a LaunchAgent on macOS.

## `oshbx prune`

`oshbx prune` deletes every sandbox of oshbx that has stopped and that no session or command uses.
Its checkouts must match what the last push or pull left.
It keeps the sandbox that holds unsynced work, that it can't read, or that has no state file.
It prints that sandbox with the command that deals with it.
It removes too the state of a sandbox that OpenShell no longer lists, and the images that oshbx no longer uses.
`--volumes` also removes the volumes that its agents persisted.

## Completions

`oshbx completion bash`, `oshbx completion zsh`, and `oshbx completion fish` print the completion script of that shell.
It works without a configuration and outside any repository.
A shell rc can load the script at each start.
