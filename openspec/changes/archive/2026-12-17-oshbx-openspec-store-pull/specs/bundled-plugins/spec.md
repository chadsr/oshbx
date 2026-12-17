# Spec Delta

## MODIFIED Requirements

### Requirement: The openspec configuration goes in

After each push the openspec plugin SHALL remove `/sandbox/.config/openspec`
and copy the host's `${XDG_CONFIG_HOME:-$HOME/.config}/openspec` there, following links.
After the push of every checkout, it SHALL register each store in the sandbox under the id the repository declares,
with the confirmation the command needs, since the sandbox has no terminal to answer.
A failure is a warning.

#### Scenario: The configuration of the host

- **WHEN** the host has an openspec configuration and a push runs
- **THEN** a copy of it's in the sandbox, and a file the agent planted there before no longer exists

#### Scenario: A store without identity metadata

- **WHEN** a repository declares a store that ignores `.openspec-store/` on the host, and a push runs
- **THEN** the sandbox has no `.openspec-store/store.yaml` for that store,
  and the plugin registers it there with `--id` set to the id the repository declares, and with `--yes`
