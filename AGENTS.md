# Agent Instructions

The tools are pinned with mise: run `mise install --locked` once, then every command as `mise exec -- <command>`.

## Commands

| Task | Command |
| --- | --- |
| Lint and build the docs | `hk check --all` |
| Fix lint findings | `hk fix --all` |
| Unit tests | `make test` |
| One test | `bats -f '<words of a test name>' tests/<spec>.bats` |
| Integration tests, on a real Docker or Podman | `make test-integration` (needs a gateway too), `make test-image` |

## Conventions

- `hk fix --all` applies the safe fixes and lists the rest, which you fix by hand.
  Never give a step of `hk.pkl` a fix that can be wrong.
- Spec-driven with OpenSpec: the requirement and scenario first, then the test named after them in `tests/<spec>.bats`.
  Run it first and watch it fail, then make it pass.
- A new command reaches `USAGE` and `COMMANDS` in `oshbx`, `completions/` and `docs/src/commands.md`.
- Keep code, docs and skills in sync: a change to what oshbx does updates `docs/` and `skills/`.
- `*.AGENTS.md` and `plugins/*/image/CLAUDE.md` are instructions for the agent in the sandbox, not for this repo.

## Tests

- Test behavior, not wording.
  Assert on what oshbx does: exit status, output, files and git state left behind, and the calls a mock logged.
- Test everything oshbx does, the instructions for the agent in the sandbox included.
- Never test documentation, such as a README or a docs page.
- Unit tests use `common_setup` and the helpers in `tests/test_helper.bash`, never a real tool.
- Name a test `<spec>: <requirement> (<scenario>): <what it checks>`.
- A gateway file that overrides `teardown` ends with `teardown_world`, which fails on anything left behind.
