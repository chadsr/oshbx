# `anthropic` plugin

The profile of the Anthropic API, for the `claude` and `opencode` harnesses.

- **Needs on the host** `ANTHROPIC_API_KEY` in a store that a credential plugin reads,
  as `openshell/ANTHROPIC_API_KEY` in `pass`.
- **Needs in the sandbox** the `claude` binary from the [claude](claude.md) harness,
  or the `opencode` binary from the [opencode](opencode.md) harness.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key in the `x-api-key` header, for `api.anthropic.com`.
