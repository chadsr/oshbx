# sandbox-policy Specification (Delta)

## MODIFIED Requirements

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

### Requirement: Linted before creation

oshbx SHALL run `openshell policy lint`, which works without a gateway,
on each network fragment alone and then on the assembled policy, before it creates a sandbox.
A fragment or a policy that doesn't lint SHALL stop oshbx, and oshbx SHALL NOT create a sandbox.
When a fragment fails, oshbx SHALL name its file.

#### Scenario: The assembled policy isn't valid

- **WHEN** the assembled policy doesn't pass the lint
- **THEN** oshbx stops with what the lint printed, and it doesn't create a sandbox

#### Scenario: A fragment that fails alone

- **WHEN** a `*.yaml` drop-in holds an entry with a field the policy of OpenShell doesn't know
- **THEN** oshbx stops with what the lint printed and the path of the drop-in, and it doesn't create a sandbox
