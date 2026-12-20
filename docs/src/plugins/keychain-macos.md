# `keychain-macos` plugin

The credentials of the provider profiles, from the keychain of macOS.

- **Needs on the host** macOS, and an entry of service `openshell` for each credential.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** the `credential` hook.

## The credential hook

A credential is a variable a profile names in its `env_vars`.
When `oshbx setup` asks for one, it asks the default credential plugin alone.
This plugin answers for each variable:

```text
security find-generic-password -s openshell -a NAME -w
```

`NAME` is the variable.
A missing entry stops `oshbx setup` and names the command that adds it,
`security add-generic-password -U -s openshell -a NAME -w`.
An entry the keychain can't show stops it too, and oshbx says so.
Where `security` isn't on PATH, the plugin gives none.

The value goes to OpenShell, which keeps it and hands the agent a placeholder.
It never enters a sandbox.

A plugin of yours that gives a credential defines `<name>_credential` in the same way.
With two or more credential plugins on, `oshbx plugins credential default NAME` says which one `oshbx setup` asks.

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
The page of each provider plugin gives its variable.
