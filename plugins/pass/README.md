# pass

The credentials of the provider profiles, from `pass`.

- **Needs on the host:** `pass`, and a password store at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
- **Needs in the sandbox:** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares:** the `secret` hook.

## The secret hook

A credential is a variable a profile names in its `env_vars`.
When `oshbx setup` asks for one, it asks every agent and plugin that has a `secret` hook, in name order.
This plugin answers for each variable that the plugins before it did not name:

```text
pass show openshell/NAME
```

`NAME` is the variable, as in `pass insert openshell/API_KEY`.
A missing entry stops `oshbx setup` and names the command to add it.
An entry that `pass` can't show stops it too, and oshbx says so.

The value goes to OpenShell, which keeps it and hands the agent a placeholder: it never enters a sandbox.

A plugin of yours that provides a credential names it in its own `secret` hook and returns 1
for the others. oshbx asks it before this one when its name sorts before `pass`.
