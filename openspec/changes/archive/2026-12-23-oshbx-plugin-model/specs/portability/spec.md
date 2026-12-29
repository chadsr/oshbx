# Spec Delta

## ADDED Requirements

### Requirement: What a sandbox needs

The README SHALL say that a sandbox needs `tar` and `gzip` for oshbx to save what the plugins persist or cache in it.
When one is missing, the save SHALL fail as a save of that kind fails.
The message SHALL name it and the two ways out: add it to the image of the sandbox, or end what the plugin persists.
The second way needs a drop-in of the plugin that holds `persist` alone.

#### Scenario: A sandbox without tar

- **WHEN** a plugin persists a directory, the sandbox has no `tar`, and a session ends
- **THEN** the save fails, the message names `tar` and says to add it to the image.
  The message also says that a `*.conf` drop-in of the plugin holding `persist` alone ends the persist,
  and the last copy stays
