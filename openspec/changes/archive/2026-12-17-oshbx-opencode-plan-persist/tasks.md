# Tasks

Each scenario of a specification is a test case in `tests/<specification>.bats`.

## 1. The plans of OpenCode

- [x] 1.1 Put the new scenarios of `bundled-agents` in `tests/bundled-agents.bats`.
      “A replacement sandbox” of “OpenCode persists its sessions” expects `<sandbox>-plan` at `/sandbox/.opencode/plan`,
      and `through_replacement` writes and checks its file in each volume it's given.
      “Planted before the push” of “What OpenCode removes” asserts on `.opencode/plugin.json` instead of `.opencode`.
      The new case “The plans stay” puts a plan and a planted file next to it there before the push.
      Verify that “A replacement sandbox” and “The plans stay” fail,
      and that the other cases of the file pass with `bats --print-output-on-failure tests/bundled-agents.bats`.
- [x] 1.2 In `agents/opencode/plugin.sh`, declare `oshbx_persist /sandbox/.opencode/plan plan`,
      and make `opencode_push_clean` remove every entry of `/sandbox/.opencode` but `plan` (design 2).
      Verify that `bats --print-output-on-failure tests/bundled-agents.bats` passes, with `OSHBX_TEST_BUSYBOX=1` too,
      and that “The plans stay” fails when `find` lacks `-maxdepth 1`.
- [x] 1.3 Say in `agents/opencode/README.md` that the agent persists `<sandbox>-plan` at `/sandbox/.opencode/plan`,
      and that it spares `plan` when it removes what the agent planted under `/sandbox/.opencode`.
      Verify `hk check --all` passes.
