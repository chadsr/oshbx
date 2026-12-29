# Spec Delta

## ADDED Requirements

### Requirement: Freedom inside the sandbox

The bundled configuration of each bundled harness SHALL turn off any sandbox of its own and SHALL deny nothing.
With that configuration alone, the agent SHALL edit, run and read without a question of permission.
Each README SHALL list what its harness still asks, which no setting removes.

#### Scenario: No sandbox of its own

- **WHEN** a bundled harness has a sandbox of its own
- **THEN** the bundled configuration turns it off

#### Scenario: It acts without asking

- **WHEN** a session starts with the bundled configuration of its harness and nothing else
- **THEN** the agent edits, runs and reads without a question of permission

#### Scenario: Each bundled rule allows

- **WHEN** someone reads the configuration oshbx bundles for a harness
- **THEN** every rule in it allows

#### Scenario: The questions that remain

- **WHEN** someone reads the README of a harness
- **THEN** it lists each question the harness puts to the user, whatever oshbx configures

### Requirement: Files a push sends in are readable

In each bundled harness, the agent SHALL read without asking, and without being denied,
whatever a push sends into the sandbox.
That covers a file named with `--with`.

#### Scenario: A file sent with the with flag

- **WHEN** a push sends a `.env` file in with `--with` and the agent reads it
- **THEN** no harness asks and none denies

### Requirement: The bundled configuration stands over the configuration of the user

The bundled configuration of each bundled harness SHALL be under `/etc`, belong to root,
and apply over the configuration a push copies in from the host.
The configuration of the host SHALL add to the bundled one and SHALL NOT replace it.

#### Scenario: It belongs to root

- **WHEN** oshbx builds the chain
- **THEN** each file of the bundled configuration of a harness is under `/etc` and belongs to root

#### Scenario: The place a harness reads over the configuration of a user

- **WHEN** someone reads the layer of a harness
- **THEN** its bundled configuration goes where its harness reads it over the configuration of a user

#### Scenario: The configuration of the host still adds

- **WHEN** the configuration of the host sets a value that the bundled configuration leaves alone
- **THEN** the agent applies it in the sandbox

### Requirement: A layer extends or overrides the bundled configuration

The README of each bundled harness SHALL give the place where a layer of the user adds configuration
that extends the bundled one.
It SHALL also say how a later layer overrides the bundled one. oshbx SHALL leave that place empty.

#### Scenario: The place is empty

- **WHEN** oshbx builds the chain with no plugin of the user
- **THEN** nothing of oshbx is in the place a layer extends with

#### Scenario: The README gives both

- **WHEN** someone reads the README of a harness
- **THEN** it gives the place a layer extends with and how a later layer overrides

### Requirement: The settings oshbx may set

Apart from three kinds of setting, the bundled configuration SHALL leave each setting of a harness at its default.
One kind is the freedom of the agent.
Another is what the sandbox needs to work.
It covers the state directory of the harness and the instructions of oshbx, plus the key when the harness needs one.
The last is the pair for a pinned image, the self-updater off and the telemetry off, for each bundled harness.
Each README SHALL say what fails without each setting oshbx sets.

#### Scenario: Nothing else is set

- **WHEN** someone lists the settings of the bundled configuration of a harness
- **THEN** each is of one of the three kinds

#### Scenario: The pair is everywhere

- **WHEN** someone reads the bundled configuration of each harness
- **THEN** each turns off its self-updater and its telemetry

#### Scenario: Each setting has its reason

- **WHEN** someone reads the README of a harness
- **THEN** it says what fails without each setting oshbx sets

## MODIFIED Requirements

### Requirement: The sandbox configuration of OpenCode

`/etc/opencode/opencode.jsonc` SHALL name the instructions file, hold the permissions for reading what a push sends in,
and nothing that belongs to one user.
It SHALL deny nothing and ask before nothing.
The provider block and the MCP server SHALL appear in it as comments.
The self-updater of OpenCode SHALL be off: the binary isn't updated from inside the sandbox,
and an update belongs in a new layer.
`/etc/profile.d/opencode.sh` turns it off.

#### Scenario: No provider in the image

- **WHEN** someone reads the file in the image
- **THEN** it has no provider block and no MCP server.
  Each is there as a comment

#### Scenario: Each rule in it allows

- **WHEN** someone reads the file in the image
- **THEN** every rule in it allows

#### Scenario: A file sent in is readable

- **WHEN** someone reads the permissions of the file in the image
- **THEN** they allow reading `*.env` and `*.env.*`

#### Scenario: No update from inside

- **WHEN** someone reads `/etc/profile.d/opencode.sh` in the image
- **THEN** it turns off the self-updater of OpenCode
