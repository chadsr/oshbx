# Spec Delta

## ADDED Requirements

### Requirement: The ask rules a plugin adds

Each bundled harness SHALL have a directory of its own under `/etc` where a plugin adds a rule
that makes the harness ask the user.
The harness asks before the agent runs a command.
The directory SHALL have one file for each plugin, named after the plugin.
A plugin that sorts later by name SHALL replace the file of an earlier one. oshbx SHALL put nothing of its own in
that directory.

#### Scenario: The place is empty

- **WHEN** oshbx builds the chain with no plugin that adds an ask rule
- **THEN** no file of a plugin is in that directory of a harness that is on,
  and the harness asks before no command on account of a plugin

#### Scenario: Two plugins add a rule each

- **WHEN** two plugins that are on add an ask rule each
- **THEN** each bundled harness that is on has a file of each, and asks before both commands

#### Scenario: A later plugin replaces a rule

- **WHEN** two plugins add a file of the same name
- **THEN** each bundled harness that is on has the file of the plugin that sorts later by name,
  and asks before the commands of that file alone

### Requirement: The ask rules in Claude Code

For Claude Code the directory SHALL be `/etc/claude-code/managed-settings.d/`,
and a file in it SHALL hold its rules under `permissions.ask`.
Claude Code merges each file after `managed-settings.json`.
A rule asks in `bypassPermissions`, and an `allow` in the settings of the host or of a project doesn't lift it.

#### Scenario: A rule asks in bypass mode

- **WHEN** a plugin adds a file with a rule under `permissions.ask`,
  and a session starts with the bundled configuration of Claude Code
- **THEN** Claude Code asks the user before the agent runs the command the rule names

#### Scenario: An allow doesn't lift it

- **WHEN** the settings of the host or of a project allow a command that a rule names
- **THEN** Claude Code still asks the user

### Requirement: The ask rules in Codex

For Codex the directory SHALL be `/etc/codex/ask`, and a file in it SHALL hold tables `[[rules.prefix_rules]]` alone.
The script of the fixed list SHALL write the tables of each file into `/etc/codex/requirements.toml`,
after the identities of the fixed list.
A rule SHALL have a `pattern` of tokens and the decision `prompt-user`.
A rule of the host or of a project SHALL NOT override it, and an approval of a session SHALL NOT satisfy it.
The build SHALL stop when a file holds another table.

#### Scenario: A rule is a rule of the requirements

- **WHEN** a plugin adds a file with a rule and the script of Codex runs
- **THEN** `requirements.toml` holds the rule after the identities of the fixed list

#### Scenario: A file holds another table

- **WHEN** a file of `/etc/codex/ask` holds a table other than `[[rules.prefix_rules]]` and the script of Codex runs
- **THEN** the build stops and names the file

#### Scenario: The script runs again

- **WHEN** the script of Codex runs again with the same files
- **THEN** `requirements.toml` is what it was after the first run

#### Scenario: The build reads the file back

- **WHEN** the layer of a plugin that adds a rule is built on the layer of Codex
- **THEN** Codex reads `requirements.toml` with the tables of the plugin at the build, and the build stops when it can't

#### Scenario: A rule asks under full access

- **WHEN** a plugin adds a file with a rule of `prompt-user`,
  and a session starts with the bundled configuration of Codex
- **THEN** Codex asks the user before the agent runs the command the rule names

#### Scenario: A project can't lift a rule

- **WHEN** the configuration of the host or of a project allows a command that a rule names
- **THEN** Codex still asks the user

### Requirement: The ask rules in OpenCode

For OpenCode the directory SHALL be `/etc/opencode/ask`, and a file in it SHALL hold an array of statements of policy.
The script of the fixed list SHALL write the statements of each file into the `policies` of
`/etc/opencode/opencode.json`, after those of the fixed list.
A statement with `deny` SHALL make OpenCode ask the user each time the agent runs the command it names.
The configuration of the host or of a project SHALL NOT lift it.
The build SHALL stop when a file isn't a JSON array.

#### Scenario: A rule is a statement of policy

- **WHEN** a plugin adds a file with a statement and the script of OpenCode runs
- **THEN** the `policies` of `opencode.json` end with that statement

#### Scenario: A file that isn't an array

- **WHEN** a file of `/etc/opencode/ask` isn't a JSON array and the script of OpenCode runs
- **THEN** the build stops and names the file

#### Scenario: The script runs again

- **WHEN** the script of OpenCode runs again with the same files
- **THEN** `opencode.json` is what it was after the first run

#### Scenario: A project can't lift a rule

- **WHEN** the configuration of the host or of a project allows a command that a statement names
- **THEN** OpenCode still asks the user

### Requirement: The README of a harness says how a plugin adds an ask rule

The README of each bundled harness SHALL say how a plugin adds a rule that asks before a command.
It SHALL name the directory of that harness, and the form of the rule in it.

#### Scenario: The README gives the place

- **WHEN** someone reads the README of a harness
- **THEN** it says how a plugin adds a rule that asks, and names the directory and the form of the rule for that harness
