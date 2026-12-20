# `openai` plugin

The profile of the OpenAI API, for the `opencode` and `codex` harnesses.

- **Needs on the host** `OPENAI_API_KEY` in a store that a credential plugin reads,
  as `openshell/OPENAI_API_KEY` in `pass`.
- **Needs in the sandbox** the `opencode` binary from the [opencode](opencode.md) harness,
  or the `codex` binary at `/usr/local/lib/codex/bin/codex`, from the [codex](codex.md) harness.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key as a Bearer token in the `authorization` header, for `api.openai.com`.
