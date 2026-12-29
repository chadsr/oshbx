# Spec Delta

## MODIFIED Requirements

### Requirement: One configuration folder

oshbx SHALL read its configuration from `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` and from nowhere else.
That folder has an optional `config` file and the directories `agents/`, `plugins/` and `bases/`.
Each of those directories is one agent, plugin or base.
`oshbx.with` is the one exception.
It is a setting of one repository. oshbx SHALL read it from the local git configuration of that repository alone.

#### Scenario: What's on

- **WHEN** the folder holds `agents/opencode` and `plugins/mise`
- **THEN** the `opencode` agent and the `mise` plugin are on.
  The others are off

## ADDED Requirements

### Requirement: The paths a repository's pushes send

The local git configuration of a repository SHALL hold the paths that every push of it sends although git ignores them,
as `oshbx.with`, one path a value.
Each path SHALL be relative to the top level of the repository and inside it,
or a pattern that `push` reads. oshbx SHALL read the setting and SHALL NOT write it.

#### Scenario: Several paths

- **WHEN** the local git configuration of a repository holds `oshbx.with` twice
- **THEN** every push of that repository sends both paths

#### Scenario: Local alone

- **WHEN** the global git configuration holds `oshbx.with`, and the local configuration of the repository doesn't
- **THEN** a push sends nothing for it

#### Scenario: Relative to the top level

- **WHEN** `oshbx.with` names `.env`, and a push runs from `pkg` of the repository
- **THEN** the push sends `.env` at the top level of the repository, at that path in the sandbox's checkout

#### Scenario: The repository itself

- **WHEN** `oshbx.with` names `.`
- **THEN** a push stops before an upload, with `.` in its message and with the command that takes it out of `oshbx.with`

#### Scenario: A pattern

- **WHEN** `oshbx.with` names `secrets/*.pem`, and a file that git ignores appears under it after that
- **THEN** the next push sends that file

#### Scenario: oshbx leaves the configuration alone

- **WHEN** a session runs in a repository whose local git configuration holds `oshbx.with`
- **THEN** the local git configuration is as it was before the session
