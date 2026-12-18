# documentation Specification

## Purpose

What the README and the documentation of oshbx must hold and link,
so that a user reads one short page and finds the rest on GitHub or on the documentation site.

## Requirements

### Requirement: The docs stand on their own

`docs/` SHALL hold a complete guide: an introduction, installation, a quick start, how sessions and the sync work,
troubleshooting and how to uninstall.
No page under `docs/` SHALL link to the README at the root.

#### Scenario: A reader never needs the README

- **WHEN** a reader opens the introduction of the docs
- **THEN** installation, the first session, troubleshooting and uninstall are each one link away,
  and no link leads to the README at the root

### Requirement: The README points to the docs

The README SHALL link to the docs, and SHALL keep what the other specs require of it: the ways to install,
the needs of the host, `allow_driver_config = true`, and the cautions on sessions and on plugins.
The README SHALL NOT hold the table of the bundled plugins, nor the list of the hooks.

#### Scenario: The README stays short

- **WHEN** someone reads the README
- **THEN** it says what oshbx does, what it needs, how to install it and how to start a session,
  and it links to the docs for everything else

#### Scenario: No table twice

- **WHEN** someone looks for the table of the bundled plugins or for the list of the hooks
- **THEN** it's under `docs/` alone

### Requirement: Short paragraphs

No paragraph of the README or of a page under `docs/` SHALL run past 120 words.
Code blocks and tables are excluded.

#### Scenario: A wall of text

- **WHEN** someone reads one of these files
- **THEN** no paragraph of plain prose runs past 120 words

### Requirement: A page for each plugin

Every bundled plugin and agent SHALL have one page under `docs/src/plugins/`, listed in the sidebar,
that holds its documentation in full.
The `README.md` in its directory SHALL be readable where oshbx is installed, without `docs/`:
it SHALL say what the plugin adds and how to turn it on, and it SHALL NOT hold a relative link to `docs/`.

#### Scenario: A new plugin

- **WHEN** a plugin is bundled
- **THEN** its page is under `docs/src/plugins/` and in the sidebar

#### Scenario: The README where oshbx is installed

- **WHEN** someone reads the README of a bundled plugin in the configuration folder of oshbx
- **THEN** it says what the plugin adds and how to turn it on, and no link of it leads into `docs/`

### Requirement: Links between pages

A link from one page under `docs/` to another SHALL be a relative link to its markdown file.
It SHALL resolve on GitHub, and on the site, where the build turns it into a link to the page.

#### Scenario: From the plugins page to a plugin

- **WHEN** a reader follows a link from the page of the bundled plugins to the page of a plugin,
  on GitHub and then on the site
- **THEN** each leads to that page

#### Scenario: Between two plugins

- **WHEN** a reader follows a link from the page of one plugin to the page of another, on GitHub and then on the site
- **THEN** each leads to the page of the other

### Requirement: The site builds with one command and publishes

`hk check --all` SHALL build the site, and SHALL fail for a page of the sidebar that has no file.
A push to the main branch that changes `docs/` SHALL publish the site on GitHub Pages.

#### Scenario: A change of the docs

- **WHEN** a commit on the main branch changes `docs/`
- **THEN** the site is built and published

#### Scenario: A page that has no file

- **WHEN** the sidebar lists a page whose file doesn't exist
- **THEN** `hk check --all` fails
