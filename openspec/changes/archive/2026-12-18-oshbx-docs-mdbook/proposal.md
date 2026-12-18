# Proposal

## Why

The README and `docs/reference.md` are the only documentation, and they're hard to read:
one 5,600-word reference mixes what a user, a plugin author and a maintainer need, in sentences of about seven words;
the README repeats parts of it, and the docs point back to the README for the basics.
The docs have no site to search, and the README of each plugin
(its real documentation) can only be found by browsing the repository.

## What Changes

- **A short README that points to the docs.**
  It has the sections of popular tool READMEs
  (pitch, features, requirements, install, quick start, usage) and keeps everything the specs require of it.
  It doesn't repeat a table or a list that the docs have.
- **A complete guide under `docs/`**, split into short pages: introduction, install, quick start, sessions, sync,
  conflicts, commands, configuration, bundled plugins, writing a plugin, troubleshooting and uninstall.
  No page links back to the README.
  `docs/reference.md` goes away.
- **A page for each plugin, in the docs.**
  Every bundled plugin and agent has a page under `docs/src/plugins/`, written in full and listed in the sidebar.
  The README in the directory of the plugin is short.
  It says what the plugin adds, needs and declares.
  It also says how to turn the plugin on, and it links to the page on the site.
  It reads the same where oshbx is installed, which has no `docs/` to link to.
- **A documentation site on GitHub Pages**, built with mdBook (MPL-2.0) from the markdown of `docs/`, with a sidebar,
  search and GitHub-style alerts, and published by a workflow.
- **One lint step builds the site, and none checks its links or its prose.**
  One lint command builds the site, and fails for a page of the sidebar that has no file. rumdl
  and vale check the prose.
  The tests cover scripts alone, and the change adds none.
- **The docs pass the lint rules as they are.**
  The README, the docs and the README of each plugin pass the rules of vale that are there,
  and two options go into `.rumdl.toml`.
  `openspec/` is linted apart from this change.

Nothing is **BREAKING**: no command, configuration or plugin changes.

## Capabilities

### New Capabilities

- `documentation`: what the README and the docs must contain and link.
  It also covers the page of each plugin with the README beside it, and the site built from the docs.

### Modified Capabilities

- `verification`: the lint also builds the documentation site.

## Impact

- **Docs:** `README.md` is rewritten.
  `docs/reference.md` is replaced by the pages under `docs/src/`.
  Each plugin and agent has a page under `docs/src/plugins/`,
  and the README in its directory is shortened to what a user needs where oshbx is installed.
- **Tooling:** `mdbook` 0.5.4 pinned in `mise.toml`; `docs/book.toml`; one `docs` step in `hk.pkl`,
  which runs `mdbook build docs`; `/docs/book/` in `.gitignore`, and `.github/workflows/pages.yml`.
  All of it works without a script of our own.
- **Lint:** two options in `.rumdl.toml`.
  `.vale.ini` is unchanged, and its rules apply to the docs as they are.
  `openspec/` keeps the rules it has: its errors are fixed apart from this change.
- **Tests:** none added.
  The assertions that pinned the text of a README go out of `tests/bundled-plugins.bats`
  and `tests/bundled-agents.bats`.
- **Specs that bind the README:** the requirements of `packaging`, `portability`, `sandbox-volumes`, `sessions`,
  `plugin-api`, `bundled-plugins` and `bundled-agents` stay met, and none changes:
  the README of each plugin keeps what it asks of it.
- **Order:** this change applies after `oshbx-github-plugin`, which edits the README and the reference.
  `oshbx-plugin-groups` is breaking for the vocabulary
  (`agents/` merges into `plugins/`, hooks change names):
  this change writes with the names in use today, and that one renames them when it's merged.
