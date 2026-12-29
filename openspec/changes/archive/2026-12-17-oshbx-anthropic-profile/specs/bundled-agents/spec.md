# Spec Delta

## ADDED Requirements

### Requirement: The example profile of the Claude Code agent

`examples/profiles/anthropic.yaml` SHALL give the `claude` binary the key of the Anthropic API the way Claude Code sends
one: the variable `ANTHROPIC_API_KEY` in the `x-api-key` header, for `api.anthropic.com` alone.

#### Scenario: The example matches the binary

- **WHEN** someone reads `examples/profiles/anthropic.yaml`
- **THEN** it declares `ANTHROPIC_API_KEY` as `auth_style: header` for the `x-api-key` header,
  and `api.anthropic.com` for `/usr/local/bin/claude`

### Requirement: The README of the Claude Code agent names its profile

The README of the Claude Code agent SHALL name the example profile of the agent.
It SHALL also name the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Claude Code agent
- **THEN** it names `examples/profiles/anthropic.yaml`, `openshell/ANTHROPIC_API_KEY` and the `x-api-key` header
