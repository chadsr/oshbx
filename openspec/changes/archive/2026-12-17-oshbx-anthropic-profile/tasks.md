# Tasks

Each scenario of a specification is a test case in `tests/<specification>.bats`.

## 1. The example profile of the Claude Code agent

- [x] 1.1 Put the two new cases of `bundled-agents` in `tests/bundled-agents.bats`.
      “The example matches the binary” reads `examples/profiles/anthropic.yaml` for `auth_style: header`
      and `header_name: x-api-key`, and “The names are there” reads `agents/claude/README.md`.
      Verify that both fail with `bats --print-output-on-failure tests/bundled-agents.bats`.
- [x] 1.2 Add `examples/profiles/anthropic.yaml` with the fields of `zai-coding-plan.yaml` (design 1 and 2).
      Verify that “The example matches the binary” passes, and that it fails when `auth_style` reads `bearer` alone,
      and again when the placement is `bearer` and `authorization`.
- [x] 1.3 Say in `agents/claude/README.md`, under “The endpoints it needs”,
      which key the sessions run with and where it goes.
      Also say which example to copy, and which entry of `pass` to add (design 4).
      Verify that “The names are there” passes.

## 2. Every example

- [x] 2.1 Make “An example to copy” of `setup` in `tests/setup.bats` run on every example (design 3).
      Verify that `bats --print-output-on-failure tests/setup.bats` passes,
      and that the case fails with the file in its message when a broken `*.yaml` is in the directory for a moment.
- [x] 2.2 In `README.md`, link `agents/claude` in the snippet of the setup and mention both examples (design 4).
      Verify `hk check --all` passes.
- [x] 2.3 Make the hint of a missing profile in `lib/oshbx/setup.sh` count no examples (design 5).
      The hint says the repository “has examples to start from”.
      Verify `bats --print-output-on-failure tests/setup.bats` passes.
