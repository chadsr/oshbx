# Commands

## Commands on a repository

`dir` stands for a directory of a project, and defaults to the current one.

| Command | Action |
| --- | --- |
| `oshbx [dir]` | Start a session with the default harness |
| `oshbx <harness> [dir]` | Start a session with `<harness>` |
| `oshbx --with PATH [harness] [dir]` | Start a session and send the gitignored `PATH` |
| `oshbx push [dir]` | Push the working tree into the sandbox |
| `oshbx push --with PATH [dir]` | Push the working tree and the gitignored `PATH` |
| `oshbx pull [dir]` | Merge sandbox changes back into the working tree |
| `oshbx pull --force [dir]` | Pull even if the sandbox diverged from the pushed commit |
| `oshbx stop [dir]` | Pull, then stop the sandbox |
| `oshbx rebuild [dir]` | Rebuild the image and recreate the sandbox |
| `oshbx discard [dir]` | Remove the sandbox, keeping unpulled changes under a git ref and what the plugins saved in it |
| `oshbx discard --state [dir]` | The same, removing every directory oshbx saved for the sandbox |

`oshbx rebuild` builds the whole chain again without the cache.
It makes the sandbox anew, and it doesn't run an agent.
The new sandbox gets the saved state of the plugins before its first session.

## Commands that take no directory

A word after one of these commands prints the usage.

| Command | Action |
| --- | --- |
| `oshbx setup` | Configure the OpenShell profiles and providers |
| `oshbx help` | Print the usage |
| `oshbx ls` | List the sandboxes of oshbx with the harnesses that have a session on them |
| `oshbx prune [--state]` | Delete stopped sandboxes without unsynced work |
| `oshbx halt` | Stop every sandbox without a session |
| `oshbx diagnose` | Check the host, the gateway, the profiles, and the configuration |
| `oshbx plugins` | List the bundled plugins and the plugins of the configuration folder, with their group, default, tier and trust |
| `oshbx plugins enable [--yes] NAME...` | Turn plugins on by adding them to `plugins=` in `config`. A plugin of the configuration folder shows what it asks for and asks for your trust first. `--yes` asks nothing |
| `oshbx plugins disable NAME...` | Turn plugins off by removing them from `plugins=` and from the line of a default. The directory of the plugin stays. The provider the plugin brought goes from OpenShell, with its profile |
| `oshbx plugins wants NAME...` | Print the wants of each plugin, on or off |
| `oshbx plugins harness` | List the plugins that start sessions |
| `oshbx plugins credential` | List the credential plugins |
| `oshbx plugins GROUP default NAME` | Set the default harness or credential plugin, which must be of that group and on |
| `oshbx completion bash\|zsh\|fish` | Print the completion script of that shell |
| `oshbx --version` | Print the version of oshbx |

## `oshbx setup`

`oshbx setup` gives the sandboxes their credentials.
A profile takes the form of a `*.yaml` in `~/.config/openshell/profiles/`.
It can also be the `profile.yaml` of an enabled plugin.
For each credential that a profile names, it asks the default credential plugin for the value.
Then it creates the provider of the profile with them, or updates it.
A value never stands on a command line.
The profile takes its credentials from `env_vars`, inline or as a block list, as `openshell profile export` writes them.
A credential with `required: false` is optional.
When the plugin doesn't give a value, the setup goes on and the provider gets a value in its place.

Run `oshbx setup` again after you replace a key.
It hands the new value to OpenShell, and sandboxes that run apply the update.

The command keeps a stamp of the profiles as they stood at setup.
A profile added or changed since stops the next session with `run 'oshbx setup'`, before it touches the sandbox.
The change takes effect when oshbx replaces the sandbox.

When two profiles have one `id`, the setup stops before it asks OpenShell for anything.
It prints the `id` and both files, and says how to keep one.

## `oshbx diagnose`

`oshbx diagnose` checks the `openshell` command, the gateway, the profiles, the providers,
and the default harness and credential plugin, as a session picks them.
It checks too the driver or the sandbox source in use, `from=` or `template=`.
It verifies that the gateway runs the compute driver that the enabled plugin names.
Then it runs the `diagnose` hooks, where `plugins/docker` checks Docker and `oshbx-sandbox`,
and the `diagnose URL` lines of the plugins, where `plugins/docker-mcp` checks its gateway.
A `copy` line whose source isn't on the machine prints a note, and the check doesn't fail.
When a check fails, the last line says to run `oshbx diagnose` again once it is fixed.

## `oshbx ls` and `oshbx halt`

`oshbx ls` prints one line per sandbox of oshbx.
Each line shows the name of the sandbox, the top level of its checkout, and the harnesses with a session on it.
The command stops with an error when the gateway doesn't answer.

`oshbx halt` stops every sandbox of oshbx that no session uses.
OpenShell starts again every sandbox that ran when its gateway stopped.
For that reason, `oshbx halt` belongs in a script that runs at boot: a unit of systemd on Linux, a LaunchAgent on macOS.

## `oshbx prune`

`oshbx prune` deletes every sandbox of oshbx that has stopped and that no session or command uses.
Its checkouts must match what the last push or pull left.
It keeps the sandbox that holds unsynced work, that it can't read, or that has no state file.
It prints that sandbox with the command that deals with it.
It removes too the state files of a sandbox that OpenShell no longer lists, and the images that oshbx no longer uses.
Before it deletes a sandbox, it saves what the plugins persist and cache in it.
`oshbx prune --state` removes that [saved state](configuration.md#saved-state) as well.

## Completions

`oshbx completion bash`, `oshbx completion zsh`, and `oshbx completion fish` print the completion script of that shell.
It works without a configuration and outside any repository.
A shell rc can load the script at each start.
