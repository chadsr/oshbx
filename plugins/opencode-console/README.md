# `opencode-console` plugin

The profile of the OpenCode Console, for the `opencode` harness.
One key serves the models of the Console and every plan of OpenCode Go.

- **Needs on the host** `OPENCODE_API_KEY` in a store that a credential plugin reads,
  as `openshell/OPENCODE_API_KEY` in `pass`.
- **Needs in the sandbox** the `opencode` binary, from the `opencode` harness.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key as a Bearer token in the `authorization` header, for `opencode.ai` under `/inference/` alone.

Turn it on with `oshbx plugins enable opencode-console`.
The [opencode-console](https://chadsr.github.io/oshbx/plugins/opencode-console.html) page of the docs has more.
