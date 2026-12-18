# Spec Delta

## MODIFIED Requirements

### Requirement: The profiles

With no profile, `oshbx diagnose` SHALL fail,
give the profiles directory and say to run `oshbx plugins enable <provider>`.
With a profile changed or added since the last setup, it SHALL fail and say to run `oshbx setup`.
Otherwise it SHALL say the profiles are as last set up.

#### Scenario: No profile

- **WHEN** the profiles directory is empty and no plugin that is on brings a profile
- **THEN** `oshbx diagnose` fails on the profiles, gives the directory and says to run `oshbx plugins enable <provider>`

#### Scenario: Changed since the setup

- **WHEN** a profile changed since the last `oshbx setup`
- **THEN** `oshbx diagnose` fails on the profiles and says to run `oshbx setup`

#### Scenario: A profile of a plugin

- **WHEN** a plugin that is on brings a profile and the profiles directory is empty
- **THEN** `oshbx diagnose` gives the provider of that profile, and doesn't fail for a missing profile
