# sandbox-calls Specification (Delta)

## Purpose

How oshbx talks to a sandbox, and the care it takes with everything that comes back: the sandbox is where the agent is, so what it prints and what it names is never trusted.

## ADDED Requirements

### Requirement: Calls to the OpenShell CLI

Every call oshbx makes to the OpenShell CLI SHALL close standard input and oshbx's lock descriptors, so that no lock outlives the command that took it. A call that runs a command in the sandbox SHALL pass `--no-login-shell`.

#### Scenario: A command in the sandbox

- **WHEN** oshbx runs a command in the sandbox
- **THEN** the call passes `--no-login-shell`, nothing on standard input, and none of the lock descriptors

### Requirement: The sandbox call

`rsh CMD [ARG...]` SHALL run in the sandbox, as the text of `sh -c`: the `sandbox.sh` of every agent and plugin that has one, then oshbx's own sandbox code. It calls `oshbx_CMD` with the arguments, and `$0` is `oshbx`.

#### Scenario: An unknown command

- **WHEN** `rsh nope` runs and no fragment defines `oshbx_nope`
- **THEN** the call fails with `unknown command: nope` on stderr

### Requirement: No code of the checkout runs for oshbx

For the git calls oshbx makes in the sandbox, the hooks, the fsmonitor and the diff drivers of the checkout SHALL be disabled. The agent could plant one, and its output would land in what oshbx reads and prints.

#### Scenario: A planted hook

- **WHEN** the agent planted a hook in the sandbox's checkout and a pull runs
- **THEN** the hook prints nothing and the pull goes on

#### Scenario: A planted diff driver or fsmonitor

- **WHEN** the agent planted a diff driver or an fsmonitor in the sandbox's checkout and a pull runs
- **THEN** neither runs

### Requirement: Output is cleaned

What the sandbox or the project prints SHALL reach the terminal with each tab as a space and each control character, C1 included, as `?`, whatever the locale.

#### Scenario: A name with control characters

- **WHEN** the name of a conflict holds control characters
- **THEN** it reaches the terminal with each control character replaced by `?`

#### Scenario: Any locale

- **WHEN** the sandbox prints during a pull in a locale that is not UTF-8
- **THEN** the output reaches the terminal without tabs or control characters

### Requirement: stderr is capped

oshbx SHALL take at most 2 MiB of stderr from the sandbox in one step. A step that prints more SHALL fail, so that the sandbox cannot fill the host's disk.

#### Scenario: A flood on stderr

- **WHEN** a sandbox step prints more than 2 MiB on stderr
- **THEN** the step fails and the pull fails instead of filling the disk

### Requirement: stderr is reported

What the sandbox printed on stderr SHALL be reported on the host's stderr, also when the step failed.

#### Scenario: A failing step

- **WHEN** a sandbox step fails after printing a message on stderr
- **THEN** the pull fails and the message is reported

### Requirement: A failed step fails the command

A sandbox step that fails SHALL fail the command that ran it, and nothing SHALL be merged onto the host's working tree after it.

#### Scenario: A step fails in a pull

- **WHEN** a sandbox step of a pull fails
- **THEN** the pull fails and nothing is merged onto the host's working tree

### Requirement: The sandbox's index is not touched

The tree of the sandbox's checkout SHALL be taken through a scratch index. The agent's index and its lock stay as the agent left them.

#### Scenario: After a pull

- **WHEN** a pull reads the sandbox's tree
- **THEN** the sandbox's index is as the agent staged it

### Requirement: Protective refs

In the sandbox's checkout, `refs/oshbx-sync/base` and `refs/oshbx-sync/next` SHALL keep the tree of the last sync and the last tree handed to a pull reachable, so that a `git gc` in the sandbox cannot prune them. They only protect: a sync SHALL go on when one cannot be written.

#### Scenario: A git gc after a push

- **WHEN** a `git gc` runs in the sandbox's checkout after a push
- **THEN** the tree of that push is still there for the next pull

#### Scenario: A tree handed to a pull

- **WHEN** a `git gc` runs in the sandbox's checkout while a pull runs
- **THEN** the tree that pull started from is still there when the pull ends

#### Scenario: A ref that cannot be written

- **WHEN** one of these refs cannot be written in the sandbox
- **THEN** no push, pull or discard fails, and a warning says what is not protected

### Requirement: What the sandbox prints is text

Only a tree or commit id SHALL go from the sandbox into the host's git, and only after it is checked to be one.

#### Scenario: Text that is not an id

- **WHEN** the sandbox prints something other than a tree id where oshbx expects one
- **THEN** oshbx stops and the text goes nowhere near the host's git
