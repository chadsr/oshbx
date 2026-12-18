# Spec Delta

## MODIFIED Requirements

### Requirement: Joining a running sandbox

A session that finds another session running on the sandbox SHALL join it: it pulls,
then starts its agent in the same sandbox.
It SHALL NOT upload the tree again, so the edits of the running session stay.
A path that `--with` names SHALL NOT be sent either, and oshbx SHALL say so before the agent starts.
When it stops before its agent runs, the session that runs SHALL keep the sandbox.

#### Scenario: Side by side

- **WHEN** `oshbx claude` runs while a session of the `opencode` agent is up
- **THEN** oshbx pulls without an upload and starts the `claude` agent in the same sandbox

#### Scenario: With the with flag

- **WHEN** `oshbx --with .env claude` runs while a session of the `opencode` agent is up
- **THEN** oshbx pulls and starts `claude` in the same sandbox without sending `.env`,
  and says so before `claude` starts

#### Scenario: A pull that fails

- **WHEN** `oshbx claude` runs while a session of the `opencode` agent is up, and the pull it begins with fails
- **THEN** oshbx stops, and the sandbox isn't stopped under the session that runs
