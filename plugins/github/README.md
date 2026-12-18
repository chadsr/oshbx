# github

Use `gh` and `git` on GitHub as you, with the token kept by OpenShell.

- **Needs on the host** a way to give `GH_TOKEN` to `oshbx setup`.
  That can be `pass` with the entry `openshell/GH_TOKEN`, or another plugin that gives credentials.
- **Needs in the sandbox** the base `alpine`, whose package `github-cli` the layer installs.
  On another base the build stops and names the base.
- **Declares** the profile `github`, a layer, and the `push_post` hook.
  It doesn't declare a network rule.

Add the token to `pass` with `pass insert openshell/GH_TOKEN`.

Turn it on with `oshbx plugins enable github`.
The [github](https://chadsr.github.io/oshbx/plugins/github.html) page of the docs has more.
