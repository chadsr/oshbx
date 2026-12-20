# Spec Delta

## MODIFIED Requirements

### Requirement: The sandbox call

`rsh CMD [ARG...]` SHALL run in the sandbox, as the text of `sh -c`: the `sandbox.sh` of every plugin that has one,
then oshbx's own sandbox code.
It calls `oshbx_CMD` with the arguments, and `$0` is `oshbx`.

#### Scenario: An unknown command

- **WHEN** `rsh nope` runs and no fragment defines `oshbx_nope`
- **THEN** the call fails with `unknown command: nope` on stderr
