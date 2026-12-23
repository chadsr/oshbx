# `keychain-macos` plugin

The credentials of the provider profiles, from the keychain of macOS.

- **Needs on the host** macOS, and an entry of service `openshell` for each credential.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** in `plugin.conf` its description, and in `plugin.sh` the `credential` hook.

Add a credential with `security add-generic-password -U -s openshell -a NAME -w`.
`NAME` is the variable, as `ANTHROPIC_API_KEY`.

Turn it on with `oshbx plugins enable keychain-macos`.
The [keychain-macos](https://chadsr.github.io/oshbx/plugins/keychain-macos.html) page of the docs has more.
