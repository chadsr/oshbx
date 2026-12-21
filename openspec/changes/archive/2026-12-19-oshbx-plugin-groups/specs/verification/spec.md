# Spec Delta

## ADDED Requirements

### Requirement: A test chooses the plugins that are on

The test helper SHALL offer a way to put a bundled plugin or base into the configuration folder of a test.

#### Scenario: A harness in a test

- **WHEN** a test puts the harness `opencode` into its configuration folder
- **THEN** that plugin alone is on for that test

## REMOVED Requirements

### Requirement: A test chooses what's on

**Reason**: Agents are plugins, and its scenario was named for an agent.

**Migration**: None.
`A test chooses the plugins that are on` says the same.
