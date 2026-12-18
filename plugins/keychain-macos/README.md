# keychain-macos

The credentials of the provider profiles, from the keychain of macOS.

- **Needs on the host:** macOS, and an entry of service `openshell` for each credential.
- **Needs in the sandbox:** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares:** the `secret` hook.

## The secret hook

A credential is a variable a profile names in its `env_vars`.
When `oshbx setup` asks for one, it asks every agent and plugin that has a `secret` hook, in name order.
This plugin answers for each variable that the plugins before it did not name:

```text
security find-generic-password -s openshell -a NAME -w
```

`NAME` is the variable.
A missing entry stops `oshbx setup` and names the command that adds it,
`security add-generic-password -U -s openshell -a NAME -w`.
An entry the keychain can't show stops it too, and oshbx says so.
Where `security` isn't on PATH, the plugin returns 1 and oshbx asks the next plugin.

The value goes to OpenShell, which keeps it and hands the agent a placeholder: it never enters a sandbox.

A plugin of yours that provides a credential names it in its own `secret` hook and returns 1
for the others. oshbx asks it before this one when its name sorts before `keychain-macos`.

## Set a credential

In a terminal of a desktop session, which unlocks the login keychain, run the commands below.
For each credential, the first command adds the entry and the second shows it:

```sh
security add-generic-password -U -s openshell -a ZAI_CODING_PLAN_API_KEY -w
security find-generic-password -s openshell -a ZAI_CODING_PLAN_API_KEY -w
security add-generic-password -U -s openshell -a ANTHROPIC_API_KEY -w
security find-generic-password -s openshell -a ANTHROPIC_API_KEY -w
```

`-w` comes last, which makes `security` ask for the password twice.
Run the command that adds an entry again to replace the key.
`security delete-generic-password -s openshell -a NAME` removes the entry.
The README of each provider plugin gives its variable.

Link one plugin that gives credentials, since `pass` stops the setup on a credential it lacks.
