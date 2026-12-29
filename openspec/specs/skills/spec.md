# skills Specification

## Purpose

The skills the repository keeps for an agent on the host that sets oshbx up or writes a plugin for it.
The document says what each covers, and that the user stays in charge of what runs.

## Requirements

### Requirement: A skill for each job

The repository SHALL contain two skills, `skills/oshbx-config` and `skills/oshbx-plugin`.
Each is a directory with a `SKILL.md` in it.
The first one, `oshbx-config`, is for setting oshbx up and for managing its configuration.
The second one, `oshbx-plugin`, is for writing a plugin.

#### Scenario: The two skills

- **WHEN** someone lists `skills/`
- **THEN** the list says `oshbx-config` and `oshbx-plugin`

### Requirement: The front matter of a skill

A skill SHALL start with front matter that has the keys `name` and `description`.
`name` SHALL equal the directory of the skill.
`description` SHALL say when to use the skill.

#### Scenario: The front matter

- **WHEN** someone reads the front matter of each `SKILL.md`
- **THEN** `name` equals the directory of the skill and `description` contains a sentence that mentions oshbx

### Requirement: A skill works on its own

A skill SHALL contain one file, `SKILL.md`.
It SHALL NOT point to `docs/` or to the site of the guide.
Every command, key, hook and refusal it relies on SHALL be in the file.

#### Scenario: One file

- **WHEN** someone lists the directory of a skill
- **THEN** they find `SKILL.md` alone

#### Scenario: No way to the guide

- **WHEN** someone searches the text of a skill for `docs/` and for `github.io`
- **THEN** the search comes back empty

### Requirement: A skill keeps to 200 lines

The `SKILL.md` of a skill SHALL run to 200 lines at most.
At that length someone can check it against the code of oshbx in one sitting.

#### Scenario: The count

- **WHEN** someone counts the lines of each `SKILL.md`
- **THEN** there are 200 at most

### Requirement: The user stays in charge

When it acts on the configuration of a user,
an agent SHALL find in `oshbx-config` the rules that keep the user in charge.
`oshbx plugins enable --yes` runs when the user asks for it.
A bundled plugin changes with a drop-in and never with an edit.
A drop-in of a bundled plugin goes to the user before an agent writes it, because oshbx doesn't ask for it.
A command line never contains a secret.

#### Scenario: A drop-in on a bundled plugin

- **WHEN** someone reads `oshbx-config` for the way to add a line to the bundled `opencode`
- **THEN** it points to a `*.conf` file under `plugins/opencode.d/` and says that oshbx doesn't ask for the file.
  It says to show the file to the user before writing it.

#### Scenario: Turning a plugin on

- **WHEN** someone reads `oshbx-config` for the way to turn on a plugin of the configuration folder
- **THEN** it says that the user answers the question of `oshbx plugins enable NAME`,
  and that `--yes` fits a script or a request of the user

### Requirement: A plugin is checked before the user turns it on

`oshbx-plugin` SHALL have an agent check a plugin it wrote with `oshbx plugins wants NAME` before the user turns it on.
It SHALL say that the user runs `oshbx plugins enable NAME` and answers the question.

#### Scenario: The wants of a plugin written

- **WHEN** someone reads `oshbx-plugin` for what to do once the files of a plugin are written
- **THEN** it says to run `oshbx plugins wants NAME` and to show the output to the user.
  It says that `oshbx plugins enable NAME` belongs to the user.

### Requirement: The example of the plugin skill

`oshbx-plugin` SHALL show one plugin in full, in a block that contains its `plugin.conf`.
With that conf at `plugins/NAME/plugin.conf` of the folder of the configuration,
`oshbx plugins wants NAME` SHALL print the wants of the plugin and exit with status 0.

#### Scenario: The wants of the example

- **WHEN** `oshbx plugins wants NAME` runs with the `plugin.conf` the skill shows at `plugins/NAME/plugin.conf`
- **THEN** it exits with status 0 and prints the description of the plugin
