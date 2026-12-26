# Spec Delta

## MODIFIED Requirements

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

- **WHEN** `sx_to state.tgz pack /sandbox/.local/share/mise/installs` runs and the sandbox prints 3 MiB on stdout
- **THEN** `state.tgz` holds those 3 MiB as the sandbox wrote them, and the step doesn't fail

### Requirement: The cap on stderr

oshbx SHALL take at most 2 MiB of stderr from the sandbox in one step, through `rsh` or through `sx_to`.
A step that prints more SHALL fail, so that the sandbox can't fill the host's disk.
The cap SHALL be on stderr alone: it SHALL NOT limit what `sx_to` writes into its file.

#### Scenario: A flood on stderr

- **WHEN** a sandbox step prints more than 2 MiB on stderr
- **THEN** the step fails and the pull fails instead of filling the disk
