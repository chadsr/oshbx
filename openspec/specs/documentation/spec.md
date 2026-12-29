# documentation Specification

## Purpose

What the README and the documentation of oshbx must hold and link.
A user then reads one short page and finds the rest on GitHub or on the documentation site.

## Requirements

### Requirement: The docs stand on their own

`docs/` SHALL hold a complete guide: an introduction, installation, a quick start, how sessions and the sync work,
what the sandbox protects, troubleshooting and how to uninstall.
No page under `docs/` SHALL link to the README at the root.

#### Scenario: A reader never needs the README

- **WHEN** a reader opens the introduction of the docs
- **THEN** installation, the first session, troubleshooting and uninstall are each one link away,
  and no link leads to the README at the root

### Requirement: The README points to the docs

The README SHALL link to the docs, and SHALL keep what the other specs require of it.
Those are the ways to install, the needs of the host, `allow_driver_config = true`,
and the cautions on sessions and on plugins.
The README SHALL NOT hold the table of the bundled plugins, nor the list of the hooks.

#### Scenario: The README stays short

- **WHEN** someone reads the README
- **THEN** it says what oshbx does, what it needs, how to install it and how to start a session.
  It links to the docs for everything else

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

Every bundled plugin SHALL have one page under `docs/src/plugins/`, listed in the sidebar,
that holds its documentation in full.
A harness is a plugin, so its page is there with the others.
The `README.md` in its directory SHALL be readable where oshbx is installed, without `docs/`.
It SHALL say what the plugin adds and how to turn it on, and it SHALL NOT hold a relative link to `docs/`.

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

### Requirement: The README says what oshbx decides

The README SHALL have a section right after the features that lists, in plain words for someone new to OpenShell,
what oshbx decides.
The list goes from the sandbox and the network to where the agent writes.
It covers the keys, the telemetry, and whether the agent asks before it acts too.
Each item SHALL be one line.

#### Scenario: A new user reads the list

- **WHEN** someone new to OpenShell reads the README
- **THEN** the list comes right after the features, with one line for each of the six choices

### Requirement: The README says what the sandbox protects

The README SHALL have a section on security of a few lines.
It SHALL say what the sandbox protects the machine from and what it doesn't,
and it SHALL link to the page of the docs on security.

#### Scenario: The section stays short

- **WHEN** someone reads the section on security of the README
- **THEN** it says that the agent doesn't ask before it acts and that agents on one repository share a sandbox.
  It says that plugins run on the machine and that a host opened is open to the agent.
  The section links to the page of the docs on security too.

### Requirement: The page on security

`docs/` SHALL have a page on security, listed in the sidebar.
It SHALL hold an overview diagram of the boundaries, with your machine, the sandbox and what lies outside them.
It SHALL say what protects the machine, what it doesn't, and where to report a vulnerability.

#### Scenario: One picture of the boundaries

- **WHEN** a reader opens the page on the site
- **THEN** the diagram is drawn, with the box of the sandbox as the boundary and the arrows that cross it

### Requirement: A vulnerability is reported in an issue

The root of the repository SHALL have a `SECURITY.md` of a few lines.
It SHALL say to report a vulnerability in an issue of the repository,
and it SHALL link to the page of the docs on security.
It SHALL NOT give an email address.

#### Scenario: Someone finds a flaw

- **WHEN** someone opens `SECURITY.md`
- **THEN** it gives the link to open an issue and the link to the page on security, and none of its lines has an `@`

### Requirement: Diagrams draw on the site

A page under `docs/` SHALL be able to hold a Mermaid diagram.
The site SHALL include the script that renders it, and SHALL load it from its own folder alone.
`hk check --all` SHALL fail when the markup of a diagram isn't in the built site, or when the script isn't.

#### Scenario: A page with a diagram

- **WHEN** the site is built
- **THEN** the HTML of the page has the markup of its diagram, and the folder of the site has the script that renders it

#### Scenario: A diagram missing from the site

- **WHEN** the HTML of a page that has a diagram doesn't have its markup
- **THEN** `hk check --all` fails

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
