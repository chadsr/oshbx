# Quick start

This page takes you from a fresh install to a first session with Claude Code.
It assumes that you have installed [OpenShell](https://docs.nvidia.com/openshell/latest/about/installation) and Docker.
To use Podman instead, turn on `podman` where it says `docker`.

## 1. Turn the plugins on

`oshbx plugins enable` turns plugins on by adding them to `plugins=` in your `config`:

```sh
oshbx plugins enable claude docker pass anthropic
```

That command turns on four plugins:

- `claude` is the harness.
  It brings Claude Code into the sandbox.
- `docker` is the driver. oshbx builds the image with Docker, and OpenShell starts the sandbox with it.
- `anthropic` brings the profile of the Anthropic API, for the key `ANTHROPIC_API_KEY`.
- `pass` is the credential plugin.
  At setup, it reads that key from `pass`.

oshbx prints one `==> enabled NAME` line per plugin.

These plugins come bundled with oshbx, so they run without asking for trust.
A plugin of your own, in `~/.config/oshbx/plugins/`,
lists what it asks for when you enable it and asks you to confirm once.
The [page of the plugins](plugins.md) describes each one.

## 2. Add the key

Store your Anthropic key in `pass`, under `openshell/` and the name of the key:

```sh
pass insert openshell/ANTHROPIC_API_KEY
```

OpenShell keeps the key, and the sandbox works with a placeholder for it.
The other credential plugins read keys from the keychain of macOS or from the Secret Service of Linux.

## 3. Set up

```sh
oshbx setup && oshbx diagnose
```

`oshbx setup` gives OpenShell the [profiles](https://docs.nvidia.com/openshell/latest/how-it-works/providers/profiles)
and the providers that the plugins bring, each with its key.
`oshbx diagnose` then checks the host, the gateway, the profiles, and the configuration.
It prints an `ok` line for each check that passes, and a `FAIL` line with a remedy for each one that fails.

## 4. Run a session

```sh
cd my-project
oshbx
```

The first run builds the image of the sandbox. oshbx prints one `==>` line per step.
It creates the sandbox and pushes your working tree into it.
Then it starts Claude Code, which works on a copy of your working tree, uncommitted edits included.

To run a specific harness, name it: `oshbx claude`.

## 5. Read the changes

When the agent exits, oshbx pulls the changes back into your working tree.
It does so whatever the exit status of the agent.
The changes come back uncommitted, on top of your own edits:

```sh
git status
git diff
```

Commit them as you would commit any other change.

If the agent and you edited the same lines of a file,
the file comes back with both versions between conflict markers. oshbx prints a `CONFLICT` line for each one.
[Conflicts](conflicts.md) shows how to resolve them.

If the pull fails for another reason, the changes stay in the sandbox.
Run `oshbx pull` to try again.
You can also run it while a session runs, to bring its work back before it ends.

## Choose a default

With one harness on, `oshbx` runs it.
With two or more on, it stops until you name one:

```sh
oshbx plugins harness default claude
```

`oshbx plugins credential default NAME` does the same when two or more credential plugins are on.
`oshbx plugins` shows the default of each group in its `DEFAULT` column.
