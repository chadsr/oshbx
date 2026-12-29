# Spec Delta

## ADDED Requirements

### Requirement: The profile of the Anthropic API

The `anthropic` plugin SHALL hold a `profile.yaml`
that gives the `claude` binary the key of the Anthropic API the way Claude Code sends one.
That is the variable `ANTHROPIC_API_KEY` as `auth_style: header` for the `x-api-key` header,
for `api.anthropic.com` alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/anthropic/profile.yaml`
- **THEN** it declares `ANTHROPIC_API_KEY` as `auth_style: header` for the `x-api-key` header,
  and `api.anthropic.com` for `/usr/local/bin/claude`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/anthropic`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the Z.ai coding plan

The `zai-coding-plan` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the Z.ai coding plan:
the variable `ZAI_CODING_PLAN_API_KEY` as `auth_style: bearer` for the `authorization` header, for `api.z.ai`.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/zai-coding-plan/profile.yaml`
- **THEN** it declares `ZAI_CODING_PLAN_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.z.ai` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/zai-coding-plan`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the OpenAI API

The `openai` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the OpenAI API through the variable `OPENAI_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.openai.com` with no `path`, because that host serves that API alone.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/openai/profile.yaml`
- **THEN** it declares `OPENAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.openai.com` with no `path` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/openai`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the OpenCode Console

The `opencode-console` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the OpenCode Console through the variable `OPENCODE_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `opencode.ai` under the path `/inference/**` alone,
which covers the models of the Console and every plan of OpenCode Go.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/opencode-console/profile.yaml`
- **THEN** it declares `OPENCODE_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `opencode.ai` with `path: /inference/**` for `/usr/local/bin/opencode`

#### Scenario: One profile for every plan

- **WHEN** the agent calls a model of the Console under `/inference/openai/v1`,
  or a model of a plan of OpenCode Go under `/inference/go/openai/v1`
- **THEN** the key resolves for both, from the one variable

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/opencode-console`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of Ollama Cloud

The `ollama-cloud` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of Ollama Cloud through the variable `OLLAMA_API_KEY`,
as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `ollama.com` under the path `/v1/**` alone, because the host serves more than that API.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/ollama-cloud/profile.yaml`
- **THEN** it declares `OLLAMA_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `ollama.com` with `path: /v1/**` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/ollama-cloud`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: The profile of the Z.ai API

The `zai` plugin SHALL hold a `profile.yaml`
that gives the `opencode` binary the key of the Z.ai API outside the coding plan.
It does so through the variable `ZAI_API_KEY`, as `auth_style: bearer` for the `authorization` header.
Its endpoint SHALL be `api.z.ai` under the path `/api/paas/v4/**` alone, because the host serves the coding plan too.
The profile SHALL name that variable and SHALL NOT contain a value of it.
The plugin SHALL hold `README.md` and nothing else.

#### Scenario: The profile matches the binary

- **WHEN** someone reads `plugins/zai/profile.yaml`
- **THEN** it declares `ZAI_API_KEY` as `auth_style: bearer` for the `authorization` header,
  and `api.z.ai` with `path: /api/paas/v4/**` for `/usr/local/bin/opencode`

#### Scenario: Nothing else

- **WHEN** someone reads `plugins/zai`
- **THEN** it holds `profile.yaml` and `README.md` alone

### Requirement: One variable a profile

No two bundled provider plugins SHALL name one credential variable,
so that any two are on together without a collision in the sandbox.
The README of each SHALL name its variable, and no README SHALL hold a value of one.

#### Scenario: Any two on together

- **WHEN** someone reads the `profile.yaml` of each bundled provider plugin
- **THEN** no variable is in two of them
