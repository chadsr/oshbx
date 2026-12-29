# Spec Delta

## ADDED Requirements

### Requirement: The policy is assembled at each start

Before oshbx creates or keeps a sandbox, it SHALL assemble its policy in the scratch folder.
It starts with the static half from `bases/<base>/policy.yaml`
and adds `network_policies:` with the entries of every `network.yaml` of the plugins that are on, in name order.

#### Scenario: Plugins with rules

- **WHEN** the plugins `mise` and `opencode` are on and both have a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then the entries of `mise`, then those of `opencode`

## REMOVED Requirements

### Requirement: Assembly at each start

**Reason**: Harnesses are plugins, so the policy has one list of fragments in name order.
Its scenario was named for the agents-first order.

**Migration**: None.
Users have nothing to do.
The requirement `The policy is assembled at each start` replaces it.
