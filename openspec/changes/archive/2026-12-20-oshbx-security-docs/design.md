# Design

## Context

- See `proposal.md` for the motivation.
- **The docs.**
  `docs/book.toml` is the root of the book, `docs/src/` has the pages and `docs/src/SUMMARY.md` the sidebar.
  The `docs` step of `hk.pkl` runs `mdbook build docs` when a file of `docs/` changes and under `--all`.
  `.github/workflows/pages.yml` runs the same command and uploads `docs/book/`.
  No test under `tests/` reads a page of the docs today.
- **mdBook has no diagram.** mdBook 0.5.4 is pinned in `mise.toml`.
  It renders images, and it has no Mermaid.
- **`mdbook-mermaid` 0.17.1** is a preprocessor.
  It turns a `mermaid` code block into a `<pre class="mermaid">` element.
  The script `mermaid.min.js` renders it in the browser, and `mermaid-init.js` picks the theme of the site.
  `mdbook-mermaid install docs` writes `[preprocessor.mermaid]` and `additional-js` into `book.toml`
  when they're missing, and the two scripts into `docs/` when they're missing.
  It leaves a file that exists alone.
- **The tool comes from crates.io.**
  Upstream lists `cargo install mdbook-mermaid` first, then `cargo-binstall` for the prebuilt binary.
  The registry of mise has no entry for the tool, so it goes by `cargo:`.
  That backend needs `rust` in the configuration.
  It runs cargo-binstall when `cargo-binstall` is there too,
  and compiles the crate when cargo-binstall doesn't find a binary.
  `mise.lock` is tracked, and the new tools go in it.
- **The jobs of CI.**
  Lint and Pages install every tool of `mise.toml`.
  The jobs that run the tests install `bats`, `jq` and the libraries of bats alone.
- **The linters.**
  A committed `mermaid.min.js` is 2.7 MB on a few lines.
  It would fail the check of large files, and biome and the check of line length would read it.

## Goals / Non-Goals

**Goals:**

- A reader who is new to OpenShell learns from the README what oshbx decides and where the boundary is.
- A diagram in a page of the docs is rendered in the browser of the reader, with the script of the site alone.
- The README gains a few lines only.

**Non-Goals:**

- A diagram of the steps of a session.
- The diagram in the README.
  GitHub draws Mermaid there, and it can be added later.
- A change to what oshbx does.

## Decisions

### 1. `mdbook-mermaid` renders the diagrams

A `mermaid` block is the same source in the docs and in a README on GitHub.

*Alternative:* an SVG rendered by hand and committed.
It renders with no tool, and every change to the diagram needs a render by hand.
*Alternative:* a script from a CDN in the page, with the markup written by hand.
The site would load code from another host.

### 2. The tool comes through `cargo:`, as upstream gives it

```toml
rust = "stable"
cargo-binstall = "1.30.0"
"cargo:mdbook-mermaid" = "0.17.1"
```

The first way of upstream is `cargo install`,
and its second is cargo-binstall for the binary. mise tries them in that order.

*Alternative:* `github:badboy/mdbook-mermaid = "0.17.1"`, a download of 2 MB with no Rust.
It isn't a way that upstream gives.

### 3. The scripts are generated at each build, and git ignores them

`mdbook-mermaid install docs` runs before `mdbook build docs`, in the `docs` step and in Pages.
It writes each script once and does nothing on the next runs.
`.gitignore` gets the two paths.

*Alternative:* commit the scripts.
The check of large files, biome and the check of line length each need an exception.
Each update of Mermaid also puts 2.7 MB more in the history.

### 4. The `docs` step checks the built site

After the build, the step fails unless `docs/book/security.html` has `class="mermaid"`
and a `docs/book/mermaid-*.min.js` is there. mdBook 0.5.4 copies each script of `additional-js` under a name with a hash
of its content, such as `mermaid-eefea253.min.js`.
It's the one place in CI where the site is built with the tools of `mise.toml`.

*Alternative:* a test of bats that builds the site.
The jobs that run the tests have no `mdbook`.

### 5. The page sits after Configuration, and the README links to it

`docs/src/security.md` goes in the sidebar after Configuration.
The README says the essentials in a few lines and links to the page, which says them with the picture.
The page has a link to the page of sessions, where the shared sandbox is explained.

### 6. The diagram is a funnel

Your repository and the plugins feed oshbx.
From oshbx the graph splits, towards Docker and towards the gateway, and both lead into the sandbox.
Out of the sandbox it splits again, towards the model and towards what a plugin opens.
Each row fans into the next, and no two arrows cross.
The label of the gateway stands for one arrow that isn't drawn, in which OpenShell asks Docker to start the sandbox.
Drawn, it puts Docker between the gateway and the sandbox and crosses the arrow of the tree.

## Risks / Trade-offs

- [`rust` joins `mise.toml`] → Lint and Pages install the Rust toolchain on each run, within their ten minutes.
  The jobs that run the tests install the tools they list, and they don't get it.
- [cargo-binstall may not find a binary for the crate] → mise compiles it, which takes minutes.
  The compile is the first way of upstream in any case.
- [`mise.lock` is tracked, and a session has no network] → The lock gets its bump on a machine with the network.
  Until then `mise install --locked` fails in the jobs that run the tests.
- [The diagram is rendered in the browser] → A reader whose browser doesn't run the script sees the text of the diagram.
- [`mermaid.min.js` loads with every page of the site] → 2.7 MB, once for a visitor, and cached after.
- [`.gitignore` returns as a conflict of a merge] → Two lines.
- [`mdbook-mermaid` is built against mdBook 0.5,
  and the pin is 0.5.4] → It prints a warning and goes on when the versions differ.
