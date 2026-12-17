# Spec Delta

## MODIFIED Requirements

### Requirement: Both agents run on the base

The binary of each bundled agent SHALL run on `alpine`, the base oshbx bundles, on x86_64 and on aarch64.
A layer that can't provide it for a base or an architecture SHALL fail the build naming that base.

#### Scenario: Alpine

- **WHEN** oshbx builds the chain on `alpine` with both agents on
- **THEN** `opencode --version` and `claude --version` run in the result

#### Scenario: Alpine on aarch64

- **WHEN** oshbx builds the chain on `alpine` with both agents on, on an aarch64 host
- **THEN** `opencode --version` and `claude --version` run in the result, and each is the binary of aarch64
