# pass

The credentials of the provider profiles, from `pass`.

- **Needs on the host:** `pass`, and a password store at `$PASSWORD_STORE_DIR`
  or `$HOME/.password-store`.
- **Needs in the sandbox:** nothing. It brings no layer, and declares no
  volume, no mount and no network rule.
- **Declares:** the `secret` hook.

## The secret hook

A credential is a variable a profile names in its `env_vars`. When
`oshbx setup` asks for one, every agent and plugin that has a `secret` hook is
asked in name order. This plugin answers for each one that no other plugin
named before it:

```text
pass show openshell/NAME
```

`NAME` is the variable, as in `pass insert openshell/ZAI_CODING_PLAN_API_KEY`.
A missing entry stops `oshbx setup` and names the command to add it; one
`pass` cannot show stops it and says so.

The value goes to OpenShell, which keeps it and hands the agent a placeholder:
it never enters a sandbox.

A plugin of yours that provides a credential names it in its own `secret` hook
and returns 1 for the others. It is asked before this one when its name
sorts before `pass`.
