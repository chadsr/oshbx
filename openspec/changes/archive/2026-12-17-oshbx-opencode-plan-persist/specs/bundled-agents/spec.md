# Spec Delta

## MODIFIED Requirements

### Requirement: OpenCode persists its sessions

The OpenCode agent SHALL persist three volumes that a replacement sandbox mounts again:
`<sandbox>-data` at `/sandbox/.local/share/opencode`,
`<sandbox>-state` at `/sandbox/.local/state/opencode` and `<sandbox>-plan` at `/sandbox/.opencode/plan`.
They hold the sessions and the prompt history of OpenCode, along with its plans.

#### Scenario: A replacement sandbox

- **WHEN** oshbx replaces the sandbox
- **THEN** the sessions, the history, and the plans of OpenCode are still there

### Requirement: What OpenCode removes

In `push_clean` the OpenCode agent SHALL remove what the agent may have planted in the sandbox,
`/sandbox/.opencode/plan` excepted.
That covers plugins and configurations under `/sandbox/.config/opencode` and `/sandbox/.opencode`,
and an `opencode.json` or `opencode.jsonc` in its HOME.
It also covers `AGENTS.md` and `CLAUDE.md` at the root of its HOME, and `/sandbox/.claude`.

#### Scenario: Planted before the push

- **WHEN** the agent planted a configuration file in its HOME and a push runs
- **THEN** both no longer exist when the agent starts

#### Scenario: The plans stay

- **WHEN** a plan is in `/sandbox/.opencode/plan` and a push runs
- **THEN** the plan is still there when the agent starts
