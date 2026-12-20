# `pass` plugin

The credentials of the provider profiles, from `pass`.

- **Needs on the host** `pass`, and a password store at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** the `credential` hook.

## The credential hook

A credential is a variable a profile names in its `env_vars`.
When `oshbx setup` asks for one, it asks the default credential plugin alone.
This plugin answers for each variable:

```text
pass show openshell/NAME
```

`NAME` is the variable, as in `pass insert openshell/API_KEY`.
A missing entry stops `oshbx setup` and names the command to add it.
An entry that `pass` can't show stops it too, and oshbx says so.

The value goes to OpenShell, which keeps it and hands the agent a placeholder.
It never enters a sandbox.

A plugin of yours that gives a credential defines `<name>_credential` in the same way.
With two or more credential plugins on, `oshbx plugins credential default NAME` says which one `oshbx setup` asks.
