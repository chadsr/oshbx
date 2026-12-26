# Quick start

## Turn the plugins on

`oshbx plugins enable NAME...` turns plugins on by adding them to `plugins=` in your `config`.
Turn on the harness you want, a driver, and the plugins that bring the keys your agent needs:

```sh
oshbx plugins enable claude docker pass anthropic
```

Run `oshbx plugins` to list every bundled plugin, with `on` or `off`.
The [page of the plugins](plugins.md) says what each one adds.
A bundled plugin is trusted with oshbx.
A plugin of your own, in `~/.config/oshbx/plugins/`,
shows what it asks for at `oshbx plugins enable` and asks you to confirm it once.

## Add a key

A harness needs the key of its provider, and a credential plugin hands the key to oshbx.
With `pass`, store the key under the name that the profile of the provider names:

```sh
pass insert openshell/ANTHROPIC_API_KEY
```

Other plugins read keys from the keychain of macOS or the Secret Service of Linux.

## Set up

```sh
oshbx setup && oshbx diagnose
```

`oshbx setup` configures the profiles and the providers of OpenShell.
`oshbx diagnose` checks the host, the gateway, the profiles, and the configuration.

## Run

```sh
cd my-project
oshbx          # start a session with the default harness
oshbx claude   # start a session with a specific harness
```

The agent runs in the sandbox, on a copy of your working tree.
When it exits, `oshbx` merges its changes back into your working tree, uncommitted.

## Choose a default

With one harness on, `oshbx` runs it.
With two or more on, it stops until you name one:

```sh
oshbx plugins harness default claude
```

`oshbx plugins credential default NAME` does the same when two or more credential plugins are on.
`oshbx plugins` shows the default of each group in its `DEFAULT` column.

## Pull again

The changes stay in the sandbox when a pull fails at the end of a session:

```sh
oshbx pull
```

Run it to retry, or to bring the work of a running session back meanwhile.
