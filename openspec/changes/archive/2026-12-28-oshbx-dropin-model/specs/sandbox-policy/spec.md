# Spec Delta

## MODIFIED Requirements

### Requirement: The policy is assembled at each start

Before oshbx creates or keeps a sandbox, it SHALL assemble its policy in the scratch folder.
It starts with the static half from `bases/<base>/policy.yaml`.
`network_policies:` gets the entries of the `*.yaml` drop-ins of the base, in name order.
Then come the entries of every `network.yaml` of the plugins that are on, in load order.
The `*.yaml` drop-ins of a plugin come after its own file.

#### Scenario: Plugins with rules

- **WHEN** the plugins `mise` and `opencode` are on and both have a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then the entries of `mise`, then those of `opencode`

#### Scenario: Rules of the base's drop-ins

- **WHEN** `bases/alpine.d/10-tools.yaml` holds the entry `tools_download` and `mise` is on with a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then `tools_download`, then the entries of `mise`
