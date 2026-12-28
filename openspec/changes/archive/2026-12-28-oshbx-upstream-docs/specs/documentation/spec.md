# Spec Delta

## ADDED Requirements

### Requirement: The docs link OpenShell for what OpenShell does

A page under `docs/` SHALL link the documentation of OpenShell for what OpenShell does and needs.
A page SHALL say only what oshbx does with it, in a short lead-in before the link.
A page SHALL NOT restate how OpenShell does it.
It SHALL NOT give a version that OpenShell needs, and SHALL NOT give the commands that check or restart its gateway.

#### Scenario: A row sends the reader upstream

- **WHEN** a row of `docs/src/troubleshooting.md` has OpenShell take the next step
- **THEN** the row says what to do in the words of oshbx,
  and it links the page of the documentation of OpenShell that gives the step

#### Scenario: A version of upstream

- **WHEN** a page of the docs comes to a version that OpenShell needs, of itself, of Docker or of Podman
- **THEN** the page links the support matrix of OpenShell, and none of its lines has the version
