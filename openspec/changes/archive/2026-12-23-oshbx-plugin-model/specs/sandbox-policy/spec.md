# Spec Delta

## ADDED Requirements

### Requirement: Network rules of a drop-in

The drop-in directory of a plugin MAY hold network rules in `*.yaml` files.
Each SHALL be a network fragment, as `Form of a network fragment` says,
that oshbx assembles after the `network.yaml` of the plugin, in name order.
The line `network` alone in a `*.conf` drop-in SHALL make oshbx assemble the rules of the plugin from its `*.yaml`
drop-ins alone.

#### Scenario: An entry added

- **WHEN** `mise.d/10-extra.yaml` holds the entry `mise_extra` and `mise` is on
- **THEN** the assembled policy contains the entries of the `network.yaml` of `mise` and `mise_extra`

#### Scenario: The rules reset

- **WHEN** `mise.d/10-reset.conf` has the line `network` alone and `mise.d/20-mine.yaml` has `mise_mine`
- **THEN** the assembled policy holds `mise_mine` and no entry of the `network.yaml` of `mise`

### Requirement: A drop-in adds and never replaces

A key that appears in two fragments SHALL stop oshbx as `A key that appears twice` says, drop-ins included:
a drop-in adds rules and never replaces one entry. oshbx SHALL cut no YAML:
it joins the files and `openshell policy lint` judges the result.

#### Scenario: An entry declared again

- **WHEN** `mise.d/10-vale.yaml` holds the key `mise_vale`, which the `network.yaml` of `mise` holds too
- **THEN** oshbx stops and names the two files

#### Scenario: A key of another plugin

- **WHEN** `mise.d/10-tools.yaml` holds the key `tools_download`, which the fragment of another plugin holds
- **THEN** oshbx stops and names the two files

### Requirement: A fragment that restricts an endpoint a profile allows

A `network.yaml` of a plugin or a `*.yaml` drop-in of its drop-in directory MAY hold an entry
for an endpoint a profile of another plugin allows.
The entry comes with the same host, port, path, protocol, enforcement and binaries,
and with `deny_rules`. oshbx SHALL assemble it with the other fragments and SHALL NOT refuse it,
and a deny SHALL win over what the profile allows.

#### Scenario: The tools of the gateway denied

- **WHEN** `docker-mcp.d/gateway-tools.yaml`, a drop-in of the user's,
  holds an entry for `host.openshell.internal` on port 8811 that denies `tools/call` for `mcp-add`,
  and a session calls `mcp-add` through the gateway
- **THEN** the gateway refuses the call, and a tool the entry doesn't name still passes

## MODIFIED Requirements

### Requirement: The policy is assembled at each start

Before oshbx creates or keeps a sandbox, it SHALL assemble its policy in the scratch folder.
It starts with the static half from `bases/<base>/policy.yaml`
and adds `network_policies:` with the entries of every `network.yaml` of the plugins that are on, in load order.
The `*.yaml` drop-ins of a plugin come after its own file.

#### Scenario: Plugins with rules

- **WHEN** the plugins `mise` and `opencode` are on and both have a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then the entries of `mise`, then those of `opencode`
