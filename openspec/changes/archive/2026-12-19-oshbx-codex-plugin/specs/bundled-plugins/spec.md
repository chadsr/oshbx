# Spec Delta

## MODIFIED Requirements

### Requirement: The profile of the OpenAI API

The `openai` plugin SHALL hold a `profile.yaml` that gives the `opencode` binary
and the `codex` binary the key of the OpenAI API through the variable `OPENAI_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.openai.com` with no `path`, because that host serves that API alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/openai/profile.yaml`
- **THEN** it declares `OPENAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.openai.com` with no `path` for `/usr/local/bin/opencode` and for `/usr/local/lib/codex/bin/codex`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/openai`
- **THEN** it holds `profile.yaml` and `README.md` alone
