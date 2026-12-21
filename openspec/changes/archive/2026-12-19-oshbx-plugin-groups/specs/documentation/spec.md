# Spec Delta

## MODIFIED Requirements

### Requirement: A page for each plugin

Every bundled plugin SHALL have one page under `docs/src/plugins/`, listed in the sidebar,
that holds its documentation in full.
A harness is a plugin, so its page is there with the others.
The `README.md` in its directory SHALL be readable where oshbx is installed, without `docs/`:
it SHALL say what the plugin adds and how to turn it on, and it SHALL NOT hold a relative link to `docs/`.

#### Scenario: A new plugin

- **WHEN** a plugin is bundled
- **THEN** its page is under `docs/src/plugins/` and in the sidebar

#### Scenario: The README where oshbx is installed

- **WHEN** someone reads the README of a bundled plugin in the configuration folder of oshbx
- **THEN** it says what the plugin adds and how to turn it on, and no link of it leads into `docs/`
