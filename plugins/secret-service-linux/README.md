# `secret-service-linux` plugin

The credentials of the provider profiles, from the Secret Service of Linux.

- **Needs on the host** a Linux host that runs a Secret Service in a desktop session.
  It also needs `secret-tool` on PATH, the package `libsecret-tools` on Debian and Ubuntu.
  Each credential is an entry of service `openshell` and username `NAME`.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** in `plugin.conf` its description, and in `plugin.sh` the `credential` hook.

Add a credential with `secret-tool store --label="openshell NAME" service openshell username NAME`.
`NAME` is the variable, as `ANTHROPIC_API_KEY`.

Turn it on with `oshbx plugins enable secret-service-linux`.
The [secret-service-linux](https://chadsr.github.io/oshbx/plugins/secret-service-linux.html) page of the docs has more.
