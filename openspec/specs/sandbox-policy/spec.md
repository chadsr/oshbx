# sandbox-policy Specification

## Purpose

oshbx creates a sandbox with one policy file.
It assembles that file from the static half of its base and the network rules every agent and plugin brings.
The file is checked offline before the sandbox exists.

## Requirements

### Requirement: Form of a network fragment

A `network.yaml` SHALL contain the entries that go under `network_policies:` and nothing else, each at column 0,
with keys of the form `<name>_<purpose>`.
Blank lines and comments are allowed anywhere.
Every other line at column 0 SHALL be an entry key. oshbx indents the entries when it assembles the policy.
A fragment that breaks this form SHALL stop oshbx, which gives the file and the line.

#### Scenario: A fragment of the mise plugin

- **WHEN** someone reads the `network.yaml` of the `mise` plugin
- **THEN** each of its keys starts with `mise_`

#### Scenario: An indented fragment

- **WHEN** a `network.yaml` holds its entries indented by two spaces
- **THEN** oshbx stops, gives the file and the line, and says to take the two leading spaces off each line

#### Scenario: A line that is no key

- **WHEN** a line at column 0 in a `*.yaml` drop-in of a plugin is not an entry key
- **THEN** oshbx stops and gives the file and the line

### Requirement: No middlewares in a fragment

A fragment SHALL NOT declare network middlewares.
A fragment with a `network_middlewares:` line at its top level SHALL stop oshbx, which gives the file.

#### Scenario: A middleware declared

- **WHEN** a `network.yaml` holds a `network_middlewares:` line at its top level
- **THEN** oshbx stops and names the file

### Requirement: A key that appears twice

A key that appears in two fragments SHALL stop oshbx, which gives both files.

#### Scenario: Two plugins, one key

- **WHEN** the fragments of two plugins both hold the key `tools_download`
- **THEN** oshbx stops and names the two files

### Requirement: The static half alone in the base

A base's `policy.yaml` SHALL contain the static half and nothing else.
A `network_policies:` key in it SHALL stop oshbx, which gives the file.

#### Scenario: Rules in the base

- **WHEN** a base's `policy.yaml` holds `network_policies:`
- **THEN** oshbx stops and names the file

### Requirement: Landlock always on

Each base SHALL require Landlock.
The sandbox never runs without the filesystem rules and fails to start instead.

#### Scenario: The base

- **WHEN** someone reads the `policy.yaml` of the `alpine` base
- **THEN** `landlock.compatibility` is `hard_requirement`

### Requirement: Mounts without write access join the policy

oshbx SHALL add the target of every mount without write access to the `read_only` list of the static half, each once.
When there are mounts without write access and that list isn't a flow sequence on one line,
oshbx SHALL stop and give the file.

#### Scenario: A mount without write access

- **WHEN** a plugin mounts a volume at `/mnt/tools` without write access
- **THEN** `/mnt/tools` is in the assembled policy's `read_only` list, once

#### Scenario: A list oshbx can't extend

- **WHEN** a base's `policy.yaml` writes `read_only` as one item per line
  and a plugin declares a mount without write access
- **THEN** oshbx stops and names the file

### Requirement: Linted before creation

oshbx SHALL run `openshell policy lint`, which works without a gateway,
on each network fragment alone and then on the assembled policy, before it creates a sandbox.
A fragment or a policy that doesn't lint SHALL stop oshbx, and oshbx SHALL NOT create a sandbox.
When a fragment fails, oshbx SHALL name its file. oshbx SHALL NOT print the output of a lint that passes.

#### Scenario: A passing lint

- **WHEN** every fragment and the assembled policy pass the lint
- **THEN** oshbx doesn't print the output of the lint

#### Scenario: The assembled policy isn't valid

- **WHEN** the assembled policy doesn't pass the lint
- **THEN** oshbx stops with what the lint printed, and it doesn't create a sandbox

#### Scenario: A fragment that fails alone

- **WHEN** a `*.yaml` drop-in holds an entry with a field the policy of OpenShell doesn't know
- **THEN** oshbx stops with what the lint printed and the path of the drop-in, and it doesn't create a sandbox

### Requirement: The policy is part of the marker

The assembled policy SHALL be part of the layout marker, so that a changed rule replaces the sandbox at its next start.

#### Scenario: A rule added

- **WHEN** a plugin adds an endpoint to its `network.yaml`
- **THEN** oshbx replaces the sandbox at its next start, after its pull

### Requirement: The policy is assembled at each start

Before oshbx creates or keeps a sandbox, it SHALL assemble its policy in the scratch folder.
It starts with the static half from `bases/<base>/policy.yaml`
and adds `network_policies:` with the entries of the `*.yaml` drop-ins of the base, in name order.
Then come the entries of every `network.yaml` of the plugins that are on, in load order.
The `*.yaml` drop-ins of a plugin come after its own file.

#### Scenario: Plugins with rules

- **WHEN** the plugins `mise` and `opencode` are on and both have a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then the entries of `mise`, then those of `opencode`

#### Scenario: Rules of the base's drop-ins

- **WHEN** `bases/alpine.d/10-tools.yaml` holds the entry `tools_download` and `mise` is on with a `network.yaml`
- **THEN** the assembled policy contains the base's static half, then `tools_download`, then the entries of `mise`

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

A `network.yaml` of a plugin, or a `*.yaml` drop-in of its drop-in directory,
MAY hold an entry for an endpoint another plugin's profile allows.
The entry has the same host, port, path, protocol, enforcement, revisions and binaries,
and `deny_rules`. oshbx SHALL assemble it with the other fragments and SHALL NOT refuse it,
and a deny SHALL win over what the profile allows.

#### Scenario: The tools of the gateway denied

- **WHEN** `docker-mcp.d/gateway-tools.yaml`, a drop-in of the user's,
  holds an entry for `host.openshell.internal` on port 8811 that denies `tools/call` for `mcp-add`,
  and a session calls `mcp-add` through the gateway
- **THEN** the gateway refuses the call, and a tool the entry doesn't name still passes
