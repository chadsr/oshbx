# `zai-coding-plan` plugin

The profile of the Z.ai coding plan, for the `opencode` harness.
The API outside the coding plan has a plugin of its own, `zai`.

- **Needs on the host** `ZAI_CODING_PLAN_API_KEY` in a store that a credential plugin reads,
  as `openshell/ZAI_CODING_PLAN_API_KEY` in `pass`.
- **Needs in the sandbox** the `opencode` binary, from the `opencode` harness.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key as a Bearer token in the `authorization` header, for `api.z.ai`.

Turn it on with `oshbx plugins enable zai-coding-plan`.
The [zai-coding-plan](https://chadsr.github.io/oshbx/plugins/zai-coding-plan.html) page of the docs has more.
