# `zai` plugin

The profile of the Z.ai API outside the coding plan, for the `opencode` harness.
The coding plan has a plugin of its own, `zai-coding-plan`.

- **Needs on the host** `ZAI_API_KEY` in a store that a credential plugin reads, as `openshell/ZAI_API_KEY` in `pass`.
- **Needs in the sandbox** the `opencode` binary, from the `opencode` harness.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key as a Bearer token in the `authorization` header, for `api.z.ai` under `/api/paas/v4/` alone.

Turn it on with `oshbx plugins enable zai`.
The [zai](https://chadsr.github.io/oshbx/plugins/zai.html) page of the docs has more.
