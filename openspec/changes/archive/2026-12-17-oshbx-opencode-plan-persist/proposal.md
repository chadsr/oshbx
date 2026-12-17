# Proposal

## Why

The plan mode of OpenCode keeps its plans in `/sandbox/.opencode/plan`,
and the OpenCode agent doesn't persist a volume there.
The plans are in the sandbox alone, and a replacement loses them.
In the same sandbox, a session that starts again finds none of its plans either:
`push_clean` removes `/sandbox/.opencode` at every push,
as a place where the agent may have planted a plugin or a configuration.

## What changes

- **The OpenCode agent persists a third volume**, `<sandbox>-plan`, at `/sandbox/.opencode/plan`.
  A replacement sandbox mounts it again.
- **`push_clean` spares `plan`** when it removes what the agent may have planted under `/sandbox/.opencode`.

Nothing is **BREAKING**. oshbx replaces a sandbox that exists at its next start, as after any change to its volumes.

## Capabilities

### New capabilities

None.

### Modified capabilities

- `bundled-agents`: the OpenCode agent persists `plan` next to `data` and `state`,
  and it spares `plan` when it removes what the agent may have planted under `/sandbox/.opencode`.

## Impact

- **Code:** `agents/opencode/plugin.sh` declares the volume and narrows `opencode_push_clean`.
- **Tests:** `tests/bundled-agents.bats` gains the case “The plans stay” of `bundled-agents` “What OpenCode removes”.
  “A replacement sandbox” expects the third mount.
  “Planted before the push” asserts on `.opencode/plugin.json` instead of `.opencode`,
  since an empty `.opencode` remains.
- **Documentation:** `agents/opencode/README.md` says what the agent persists and what it spares.
- **Each sandbox gets one more volume,** `<sandbox>-plan`, next to `-data` and `-state`.
  `oshbx prune` treats it as it treats those two.
- **The tests don't show a real sandbox,** since they mock OpenShell and Docker.
  A start in a real sandbox shows that the user of the image can write in `plan`.
