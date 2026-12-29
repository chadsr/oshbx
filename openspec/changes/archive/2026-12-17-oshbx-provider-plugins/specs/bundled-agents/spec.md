# Spec Delta

## MODIFIED Requirements

### Requirement: The README of the Claude Code agent names its profile

The README of the Claude Code agent SHALL name the plugin that brings the profile of the agent.
It SHALL also name the entry of `pass` that holds the key, and the header the key goes in.

#### Scenario: The names are there

- **WHEN** someone reads the README of the Claude Code agent
- **THEN** it gives the `anthropic` plugin, `openshell/ANTHROPIC_API_KEY` and the `x-api-key` header

## REMOVED Requirements

### Requirement: The example profile of the Claude Code agent

**Reason**: The profile is no longer an example to copy.
It's the `profile.yaml` of the `anthropic` plugin, and `bundled-plugins` says what it holds.
**Migration**: None.
Run `oshbx plugins enable anthropic` in place of the copy.
