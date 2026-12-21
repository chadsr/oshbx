# Spec Delta

## MODIFIED Requirements

### Requirement: A layer builds on every base

A layer SHALL build on every base that oshbx bundles, on x86_64 and on aarch64.
It copies a pinned binary from an upstream image, or it branches on the package manager or on the architecture.
A layer that can't support a base or an architecture SHALL fail the build with a message that gives the base.

#### Scenario: A binary for one libc

- **WHEN** the binary of a layer doesn't exist for the libc of the selected base
- **THEN** the build fails and the message gives the base

#### Scenario: A build on aarch64

- **WHEN** oshbx builds the chain on an aarch64 host, such as an Apple Silicon Mac
- **THEN** every bundled layer builds, and the binary of each runs in the result

#### Scenario: An image of one architecture

- **WHEN** a layer copies from an image pinned by a digest that has no aarch64
- **THEN** `make test-image` fails before a build, and the message gives the image
