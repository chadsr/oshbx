# Spec Delta

## MODIFIED Requirements

### Requirement: The plugin file declares without acting

`plugin.sh` is bash that oshbx sources for every command but `ls`, `halt` and `plugins`.
It SHALL declare and do nothing else.
Output and checks of the host belong in a hook.

#### Scenario: `ls` and `halt` skip it

- **WHEN** `oshbx ls`, `oshbx halt`, `oshbx plugins`, `oshbx plugins enable NAME` or `oshbx plugins disable NAME` runs
- **THEN** oshbx doesn't source `plugin.sh`

#### Scenario: Every other command loads it

- **WHEN** any other command runs
- **THEN** oshbx sources the `plugin.sh` of every agent and plugin that is on before anything else
