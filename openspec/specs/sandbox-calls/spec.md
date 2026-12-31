# sandbox-calls Specification

## Purpose

How oshbx talks to a sandbox, and the care it takes with everything that comes back.
The sandbox is where the agent is, so what it prints and what it names is never trusted.

## Requirements

### Requirement: Calls to the `OpenShell` command

Every call oshbx makes to the `openshell` command SHALL close standard input and oshbx's lock descriptors.
That way each lock ends with the command that took it.
A call that runs a command in the sandbox SHALL pass `--no-login-shell`.

#### Scenario: A command in the sandbox

- **WHEN** oshbx runs a command in the sandbox
- **THEN** the call passes `--no-login-shell`, nothing on standard input, and none of the lock descriptors

### Requirement: The sandbox call

`rsh CMD [ARG...]` SHALL run in the sandbox, as the text of `sh -c`.
For a plugin that has them, the text has its `sandbox.sh` and then the `*.sh` drop-ins of its drop-in directory.
Plugins come in load order, and the sandbox code of oshbx comes last.
It calls `oshbx_CMD` with the arguments, and `$0` is `oshbx`.
`sx_to FILE CMD [ARG...]` SHALL run the same call with what the sandbox prints on stdout going into FILE as it is.
An archive SHALL leave the sandbox that way and no other.

#### Scenario: An unknown command

- **WHEN** `rsh nope` runs and no drop-in defines `oshbx_nope`
- **THEN** the call fails with `unknown command: nope` on stderr

#### Scenario: A stream to a file

- **WHEN** `sx_to state.tzst pack /sandbox/.local/share/mise/installs` runs and the sandbox prints 3 MiB on stdout
- **THEN** `state.tzst` holds those 3 MiB as the sandbox wrote them, and the step doesn't fail

### Requirement: No code of the checkout runs for oshbx

For the git calls oshbx makes in the sandbox, oshbx SHALL turn off the hooks, the fsmonitor,
and the diff drivers of the checkout.
The agent could plant one, and its output would then be part of what oshbx reads and prints.

#### Scenario: A planted hook

- **WHEN** the agent planted a hook in the sandbox's checkout and a pull runs
- **THEN** the hook doesn't run and the pull goes on

#### Scenario: A planted diff driver or fsmonitor

- **WHEN** the agent planted a diff driver or an fsmonitor in the sandbox's checkout and a pull runs
- **THEN** neither runs

### Requirement: Cleaning of the output

What the sandbox or the project prints SHALL reach the terminal with each tab as a space.
Each control character, C1 included, becomes `?`, whatever the locale.

#### Scenario: A name with control characters

- **WHEN** a conflict name contains control characters
- **THEN** it reaches the terminal with each control character replaced by `?`

#### Scenario: Any locale

- **WHEN** the sandbox prints during a pull in a locale that is not UTF-8
- **THEN** the output comes to the terminal without tabs or control characters

### Requirement: The cap on stderr

oshbx SHALL take at most 2 MiB of stderr from the sandbox in one step, through `rsh` or through `sx_to`.
A step that prints more SHALL fail, so that the sandbox can't fill the host's disk.
The cap SHALL be on stderr alone: it SHALL NOT limit what `sx_to` writes into its file.

#### Scenario: A flood on stderr

- **WHEN** a sandbox step prints more than 2 MiB on stderr
- **THEN** the step fails and the pull fails instead of filling the disk

### Requirement: Reporting of stderr

What the sandbox printed on stderr SHALL go to the host's stderr, also when the step failed.

#### Scenario: A failing step

- **WHEN** a sandbox step fails after printing a message on stderr
- **THEN** the pull fails and the host's stderr has the message

### Requirement: A failed step fails the command

A sandbox step that fails SHALL fail the command that ran it,
and oshbx SHALL merge nothing onto the host's working tree after it.

#### Scenario: A step fails in a pull

- **WHEN** a sandbox step of a pull fails
- **THEN** the pull fails and oshbx merges nothing onto the host's working tree

### Requirement: The sandbox's index isn't touched

oshbx SHALL read the tree of the sandbox's checkout through a scratch index.
The agent's index and its lock stay as the agent left them.

#### Scenario: After a pull

- **WHEN** a pull reads the sandbox's tree
- **THEN** the sandbox's index is as the agent staged it

### Requirement: Protective refs

In the sandbox's checkout, `refs/oshbx-sync/base` and `refs/oshbx-sync/next` SHALL keep the tree of the last sync
and the last tree handed to a pull reachable.
That way a `git gc` in the sandbox can't prune them.
These refs protect and do nothing else.
A sync SHALL go on when oshbx can't write one.

#### Scenario: A git gc after a push

- **WHEN** a `git gc` runs in the sandbox's checkout after a push
- **THEN** the tree of that push is still there for the next pull

#### Scenario: A tree handed to a pull

- **WHEN** a `git gc` runs in the sandbox's checkout while a pull runs
- **THEN** the tree that pull started from is still there when the pull ends

#### Scenario: A ref that oshbx can't write

- **WHEN** oshbx can't write one of these refs in the sandbox
- **THEN** no push, pull or discard fails, and a warning says what's not protected

### Requirement: Ids alone go into the host's git

A tree or commit id SHALL be the one value to go from the sandbox into the host's git. oshbx SHALL check it
before it does.

#### Scenario: Text that is not an id

- **WHEN** the sandbox prints something other than a tree id where oshbx expects one
- **THEN** oshbx stops and the text goes nowhere near the host's git
