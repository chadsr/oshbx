# Proposal

## Why

`plugins/pass`, `oshbx setup` and `oshbx diagnose` take the name of the variable a profile declares,
so they're ready for the key of the Anthropic API.
The path to them isn't.
`examples/profiles/` contains one example, for Z.ai, and it places its key as a Bearer token in `Authorization`.
Claude Code sends `ANTHROPIC_API_KEY` in the `x-api-key` header,
and the documentation of OpenShell says a key resolves in the header its profile declares.
A copy of the example with the names changed declares the wrong header.
Neither `agents/claude/README.md` nor `README.md` says which variable, which header or which entry of `pass` to use.

## What Changes

- **`examples/profiles/anthropic.yaml` is a second example to copy**, for the Claude Code agent:
  `ANTHROPIC_API_KEY` in the `x-api-key` header, for `api.anthropic.com`.
- **Every example is a tested profile**, not the first in alphabetical order alone.
- **`agents/claude/README.md` names the profile**: the example to copy and the entry of `pass` that holds the key.
  It also says which header the key goes in.
- **`README.md` links the Claude Code agent** and names both examples.
- **The hint of `oshbx setup` no longer says the repository has one example.**

Nothing is **BREAKING**.

## Capabilities

### New capabilities

None.

### Modified capabilities

- `setup`: the `examples/profiles` directory holds a profile for each bundled agent,
  and each one is a profile `oshbx setup` imports once a user copied it.
- `bundled-agents`: the Claude Code agent has an example profile
  that gives the `claude` binary the key the way Claude Code sends one, and its README names it.

## Impact

- **Examples:** `examples/profiles/anthropic.yaml` is new, with the fields of `zai-coding-plan.yaml`.
- **Code:** one message.
  With no profile, `lib/oshbx/setup.sh` says the repository “has examples to start from”.
  `plugins/pass`, `lib/oshbx/lifecycle.sh` and `lib/oshbx/diagnose.sh` are as they are.
- **Tests:** `tests/setup.bats` runs “An example to copy” on every example.
  `tests/bundled-agents.bats` gains the two cases of the new requirement.
- **Documentation:** `agents/claude/README.md`, `README.md`.
- **A gateway and its supervisor have to be new enough** to place a credential in a header other than `Authorization`.
  The example of Z.ai didn't need that.
- **The tests mock OpenShell.**
  `openshell profile lint` on the new example and a session against the API are to run on a gateway:
  this checkout has none.
