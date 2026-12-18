# ollama-cloud

The profile of Ollama Cloud, for the `opencode` agent.

- **Needs on the host** `OLLAMA_API_KEY` in a store that a credential plugin reads,
  as `openshell/OLLAMA_API_KEY` in `pass`.
- **Needs in the sandbox** the `opencode` binary, from the `opencode` agent.
  This plugin has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** `profile.yaml`, a provider profile of OpenShell.
  It sends the key as a Bearer token in the `authorization` header, for `ollama.com` under `/v1/` alone.

Turn it on with `oshbx plugins enable ollama-cloud`.
The [ollama-cloud](https://chadsr.github.io/oshbx/plugins/ollama-cloud.html) page of the docs has more.
