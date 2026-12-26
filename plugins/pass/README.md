# `pass` plugin

The credentials of the provider profiles, from `pass`.

- **Needs on the host** `pass`, and a password store at `$PASSWORD_STORE_DIR` or `$HOME/.password-store`.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** in `plugin.conf` its description, and in `plugin.sh` the `credential` hook.

`oshbx setup` asks for each credential with `pass show openshell/NAME`, where `NAME` is the variable.
Add one with `pass insert openshell/NAME`.

Turn it on with `oshbx plugins enable pass`.
The [pass](https://chadsr.github.io/oshbx/plugins/pass.html) page of the docs has more.
