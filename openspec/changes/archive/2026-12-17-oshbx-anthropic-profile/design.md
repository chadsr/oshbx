# Design

## Context

See proposal.md, “Why”.

- `examples/profiles/zai-coding-plan.yaml` is the one example: `auth_style: bearer`, `header_name: authorization`,
  `stable_placeholder: true`, and `binaries: [/usr/local/bin/opencode]`.
- `tests/setup.bats` runs “An example to copy” on the first example in alphabetical order, `head -n 1`.
  `anthropic.yaml` would be that one, and the case would stop covering the example of Z.ai.
- oshbx asks `pass` once for every name in `env_vars` of a profile.
- The layer of the agent installs the binary at `/usr/local/bin/claude`.
  `managed-settings.json` turns off the telemetry and the error reporting.
- Upstream OpenShell publishes two profiles for this: `anthropic.yaml`
  (`ANTHROPIC_API_KEY` as `x-api-key`, for `api.anthropic.com`)
  and `claude-code.yaml` (the variables `ANTHROPIC_API_KEY` and `CLAUDE_API_KEY`,
  plus the hosts `statsig.anthropic.com` and `sentry.io`).

## Goals / Non-Goals

**Goals:**

- A user of `oshbx claude` copies one file and adds one entry to `pass`, and `oshbx setup` does the rest.
- The example of Z.ai stops being a trap for whoever copies it and changes the names.

**Non-Goals:**

- A profile for each host Claude Code can run against,
  from Bedrock and Vertex to a stand-in behind `ANTHROPIC_BASE_URL`.
- The same key for the opencode agent.
- A change in what the plugin `pass`, `oshbx setup` and `oshbx diagnose` do: they're ready.

## Decisions

### 1. The key goes in `x-api-key`, as `ANTHROPIC_API_KEY`

The example declares `env_vars: [ANTHROPIC_API_KEY]`, `auth_style: header` and `header_name: x-api-key`.

The documentation of Claude Code says `ANTHROPIC_API_KEY` goes as the `X-Api-Key` header.
The documentation of OpenShell says a key resolves in the header its profile declares,
`Authorization` when the profile declares none, and that it compares header names without case.

Alternative: `ANTHROPIC_AUTH_TOKEN`, which goes as `Bearer` in `Authorization`.
Then the example of Z.ai is right with the names changed alone.
The documentation describes that variable as a custom value for the header,
and names `ANTHROPIC_API_KEY` for the key of the API, as the profile upstream publishes does.
Upstream OpenShell and every OpenShell profile for Anthropic in the repositories found write the two lines as a pair.
No document says what `bearer` sends to a header other than `Authorization`.
The case “The example matches the binary” pins `auth_style: header` with `header_name: x-api-key`.
A copy that changes the header alone fails, as one that puts the example back on Bearer does.

### 2. One profile with the fields of the example of Z.ai, `id: anthropic`

It copies the fields of `zai-coding-plan.yaml` one for one: `category: inference`, `inference_capable: true`,
`required: true`, `stable_placeholder: true`, one endpoint of `rest`, `read-write` and `enforce`,
and the variables as an inline list, which the case of `setup` reads.

- One variable.
  `CLAUDE_API_KEY` next to `ANTHROPIC_API_KEY` would make `oshbx setup` ask `pass` for two entries of one key.
- One host.
  The sessions don't reach `statsig.anthropic.com` or `sentry.io`: the managed settings turn the telemetry off,
  and `agents/claude/README.md` records a session of 2.1.340 that made one request, to the API.
- `binaries: [/usr/local/bin/claude]` alone.
  Whoever wants the key for the opencode agent too adds `/usr/local/bin/opencode` to the copy.

### 3. The case of `setup` runs on every example

“An example to copy” becomes one case with a loop over every `*.yaml` of `examples/profiles`, in alphabetical order.
`run` calls a function with the path of each example.
A failure then shows the example and the output of the setup.
Before each example, the profiles directory contains that example alone,
and the stamp and the log of the mock are empty.

Alternative: one case per example through a helper, as `through_replacement` in `tests/bundled-agents.bats`.
A new example would run in no case until someone adds one.

### 4. The READMEs give the path

- `agents/claude/README.md`, under “The endpoints it needs”: the sessions run with `ANTHROPIC_API_KEY`,
  which Claude Code sends in `x-api-key`.
  Copy `examples/profiles/anthropic.yaml`, add the entry `openshell/ANTHROPIC_API_KEY` to `pass`, and run `oshbx setup`.
  It says why the placement differs from the one of the example of Z.ai.
  The source is the page on environment variables, which the README already lists.
- `README.md`: the snippet of the setup links `agents/claude` and names both examples.

### 5. The hint of `oshbx setup` doesn't count the examples

With no profile, `oshbx setup` says the repository “has one to start from”.
With two examples that's wrong, so it says “has examples to start from”, and a third example doesn't touch it.
The case “No profile” asserts the message only up to “copy a provider profile there”, so it stays as it is.

## Risks / Trade-offs

- [The gateway or its supervisor is too old to place a key in a header other than `Authorization`] → The documentation
  of OpenShell says to upgrade the gateway first.
  The example of Z.ai doesn't show it.
  `openshell profile lint -f examples/profiles/anthropic.yaml` and a session on a gateway confirm it before a release.
- [`network.yaml` of the agent and the profile both allow `api.anthropic.com` to `/usr/local/bin/claude`] → Each allows
  the same host to the same binary.
  The gateway composes both, which the tests mock.
  The same session on a gateway shows it.
- [`stable_placeholder` is an opt-in that `openshell` checks with the gateway] → The example of Z.ai already asks
  for it, so this asks for nothing new.
- [The cases pin strings of two files] → A rewording that keeps the names passes.
