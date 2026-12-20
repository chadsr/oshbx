# Proposal

## Why

A user who is new to OpenShell can't tell from the README what oshbx decides for them.
The README has the tagline, three features and the needs of the host, and the cautions are in two places,
without a picture of the boundaries.
What the sandbox protects a machine from, and where to report a vulnerability, aren't in it either.

## What Changes

- **The README lists what oshbx decides.**
  A short section after the features, in plain words for someone new to OpenShell.
  It covers the sandbox, the network, where the agent writes, the keys, whether the agent asks before it acts,
  and telemetry.
- **The README gets a section on security.**
  A few lines on what the sandbox protects and what it doesn't, with a link to the page of the docs.
- **The docs get a page on security,** with an overview diagram that shows your machine,
  the sandbox and what lies outside them.
- **Diagrams are rendered on the site.**
  `mdbook-mermaid` becomes a tool of `mise`, and the docs command runs its `install` before each build.
  Git ignores the two scripts it writes.
- **A `SECURITY.md` of three lines** says to report a vulnerability in an issue.
- **`rust` and `cargo-binstall` become tools of `mise` too.**
  The `cargo:` backend needs the first, and takes a prebuilt binary with the second.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `documentation`: gains `The README says what oshbx decides`, `The README says what the sandbox protects`,
  `The page on security`, `A vulnerability is reported in an issue` and `Diagrams draw on the site`.
  `The docs stand on their own` lists the page among the guide.

## Impact

- **Tooling:** `mise.toml` and `mise.lock` gain `rust`, `cargo-binstall` and `cargo:mdbook-mermaid` 0.17.1.
  The jobs Lint and Pages of CI install every tool, and they install these too.
- **The build of the docs:** `docs/book.toml`, `hk.pkl` and `.github/workflows/pages.yml`.
- **Files:** `README.md`, `SECURITY.md`, `docs/src/security.md`, `docs/src/SUMMARY.md` and `.gitignore`.
