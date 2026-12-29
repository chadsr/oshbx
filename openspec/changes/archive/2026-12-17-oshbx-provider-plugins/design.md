# Design

## Context

See proposal.md, “Why”.

- **Profiles today.**
  `profiles()` in `lib/oshbx/setup.sh` globs `*.yaml` of `~/.config/openshell/profiles/` into `PROFILE_FILES`.
  `setup()` lints each profile, imports or updates it, asks a plugin for every variable in `env_vars`,
  and creates or updates a provider with `--credential NAME`.
  `create_sandbox()` passes one `--provider` per profile.
  The stamp of the last setup and the layout marker hash `PROFILE_FILES`.
  `diagnose()` builds the same list again, so that it reports every failure and stops at none.
- **Plugins today.**
  A directory under `~/.config/openshell/plugins/`, usually a link that `oshbx plugins enable` makes to the tree.
  `load_plugin()` accepts it when it contains one of four files: `plugin.sh`, `image/`, `network.yaml` or `sandbox.sh`.
- **What OpenShell does with a profile.** - **What OpenShell does with a profile.**
  A profile declares a credential and doesn't contain its value.
  `env_vars` gives the variable.
  `auth_style` and `header_name` say where its value goes.
  `endpoints` with `binaries` say which binary may reach which host and path.
  The provider stores the value: `oshbx setup` passes it as `--credential NAME`,
  through the environment and never on a command line.
  A process of the sandbox sees a placeholder.
  The gateway resolves it only for a request of an allowed binary to a declared host and path,
  in the declared placement.
  Anything else fails with `credential_endpoint_mismatch` or `credential_placement_mismatch`.
  A credential binding cannot widen the network policy,
  and a profile-backed provider contributes its endpoints to the effective policy of the sandbox.
  When two attached profiles give one variable, they collide: the variable is absent from the sandbox.
- **Where the new profiles come from.**
  OpenShell publishes `providers/openai.yaml` in its repository.
  OpenCode 2.5.1, the version of the bundled agent, gives the variable of each of its providers.
  Each is in `packages/ai/src/providers/` and in the catalog of models.dev.
  It sends the key as a Bearer token in the `Authorization` header.
  The variable of each new profile is the one OpenCode reads for that provider.
  The Console of OpenCode serves its models and every plan of Go from `https://opencode.ai/inference`,
  under `OPENCODE_API_KEY`.
- **The constraints of the core.**
  The core refers to no tool (`plugin-api`), and its messages don't either.
  The line of usage is asserted word for word.
  The mock of OpenShell accepts any profile.
  The CLI 0.1.12 lints one only against an active gateway, which wasn't at hand here.

## Goals / Non-Goals

**Goals:**

- `oshbx plugins enable <provider>` is all a user does to get a provider.
  `oshbx setup` does the rest, as it does for a copied profile today.
- Each bundled profile puts its key where its client sends it, and nowhere else.
- Any two bundled providers are on together.

**Non-Goals:**

- A command or a kind of its own for providers, and a dependency between an agent and a provider.
- A plugin per plan of OpenCode: one key and one prefix serve the models of the Console and every plan of Go.
- The variants of Z.ai for China, which run behind another host and another variable.
- A profile for a self-hosted or an OpenAI-compatible endpoint.
  “Context” says where each profile came from, which is what writing one takes.
- A tighter `zai-coding-plan`: it's host-wide today and it works.
  Its three paths are a change to confirm on a gateway first.
- Renaming `ZAI_CODING_PLAN_API_KEY` to `ZAI_API_KEY`: the two Z.ai plugins would then collide.

## Decisions

### 1. A provider is a plugin, and `profile.yaml` is a file of a plugin

`load_plugin()` takes a fifth file: a plugin that holds a `profile.yaml` loads with that file alone.

A provider is a choice a user makes and swaps, like an agent, a driver or a credential store.
The same command turns it on and off, and the same overview lists it with the rest.

**A plugin is never named as an agent.** oshbx keys a directory (`OSHBX_DIR`),
the hooks (`<name>_<hook>`) and the credentials (`<name>_secret`) by the bare name,
and `oshbx plugins enable` resolves a name to an agent first.
A plugin named `opencode` would take the place of the agent: its layer and its network rules would stop being found,
and nothing would say so.
`load_plugin()` stops a plugin named as an agent that is on.
For that reason, the provider of OpenCode is `opencode-console`:
the Console is what OpenCode calls the service that serves its models and the plans of Go.

*Alternative: a third kind, `providers/`, and `oshbx providers`.*
*Alternative: a third kind, `providers/`, and `oshbx providers`.*
The loader, the overview, the enable and the disable would learn a new word.
Learning it would also fall to five completions and three capabilities, for an act that is the same one.

*Alternative: an agent brings the profiles of its providers.*
Nobody could turn `opencode` on without a key of Z.ai.

### 2. One list of profiles, built in one place

`profile_files()` in `lib/oshbx/setup.sh` fills `PROFILE_FILES`: the `*.yaml` of the folder, sorted,
then the `profile.yaml` of each plugin that is on, in the order `load_plugins` sorted them.
`profiles()` calls it, and `diagnose()` calls it in place of the glob it repeats.
The stamp, the layout marker and `create_sandbox()` read `PROFILE_FILES` and don't change.

A plugin's profile is a profile.
Turning the plugin on changes the stamp, and the next command then stops with a request to run `oshbx setup`,
which creates the provider.
It also changes the layout marker, and the next start then replaces the sandbox.
That's what adding a file to the folder does today.

*Alternative: a hook that each plugin runs to add its profiles.* One glob doesn't need a protocol.

### 3. The setup stops on two profiles with one `id`

`profiles()` compares the ids before any call to OpenShell, and stops naming the `id`,
both files and the way to keep one:
`two profiles have the id ID: FILE and FILE; delete a file of the folder, or run 'oshbx plugins disable NAME' for the one of a plugin`.

A user who copied `anthropic.yaml` has two once the plugin is on.
OpenShell keeps one alone, silently, and a profile imported from a file is updated from that file.
The user wouldn't know which one is in use.

*Alternative: the profile of the plugin takes precedence, or the one of the folder.* Both are silent.

### 4. A message gives both ways and never gives a provider

- `profiles()`:
  `no profiles found in DIR: turn on a plugin that brings one with 'oshbx plugins enable <provider>', or copy a profile there`.
- `diagnose()`:
  `FAIL  profiles: none in DIR; turn on a plugin that brings one with 'oshbx plugins enable <provider>' or copy a profile there, and run 'oshbx setup'`.
- `preflight()`:
  `run 'oshbx setup': a profile in DIR or of a plugin changed or was added since the last setup, or there was none`.

`<provider>` is a placeholder, the way `<agent>` is in the message of diagnose.

### 5. The profiles

Each follows the format of the profile of Z.ai: `category: inference`, `inference_capable: true`,
one credential with `stable_placeholder: true`, and an endpoint on port 443 with `protocol: rest`,
`access: read-write` and `enforcement: enforce`.
The plugin is named as the profile, and contains the profile and a README alone.

| Plugin | Variable | Placement | Host and path | Binary |
| --- | --- | --- | --- | --- |
| `anthropic` | `ANTHROPIC_API_KEY` | `header`, `x-api-key` | `api.anthropic.com` | `claude` |
| `zai-coding-plan` | `ZAI_CODING_PLAN_API_KEY` | `bearer`, `authorization` | `api.z.ai` | `opencode` |
| `openai` | `OPENAI_API_KEY` | `bearer`, `authorization` | `api.openai.com` | `opencode` |
| `opencode-console` | `OPENCODE_API_KEY` | `bearer`, `authorization` | `opencode.ai`, `/inference/**` | `opencode` |
| `ollama-cloud` | `OLLAMA_API_KEY` | `bearer`, `authorization` | `ollama.com`, `/v1/**` | `opencode` |
| `zai` | `ZAI_API_KEY` | `bearer`, `authorization` | `api.z.ai`, `/api/paas/v4/**` | `opencode` |

The binaries are `/usr/local/bin/<name>`.

**A `path` when the host serves more than the one API.**
`opencode.ai` serves the site and the console, `ollama.com` the site and the registry, `api.z.ai` the coding plan.
Under a path, the key resolves there alone, and a request of the binary elsewhere on the host is denied:
the profile fails closed.
`api.openai.com` and `api.anthropic.com` serve one API each, as the profile that OpenShell publishes for OpenAI says.
`zai-coding-plan` stays as it is.

**One plugin for the Console.**
The models of the Console are under `/inference/<family>/` and the plans of Go under `/inference/go/`,
so `/inference/**` covers both.
They read one variable.
The Console documents one Bearer token in the `Authorization` header for every endpoint of its API.
A plan of Go covers the API keys of the workspace.
Which plan answers is a matter of the account, not of the profile.

**The placement follows the client.**
Claude Code sends `ANTHROPIC_API_KEY` in `x-api-key`.
OpenCode sends the key of its other providers as a Bearer token in the `Authorization` header.

**`ZAI_API_KEY` for `zai`.**
It's the variable OpenCode 2.5.1 reads for its `zai` provider.

### 6. One variable a profile, and the coding plan keeps its variable

No two bundled profiles give one variable, and any set of them is on together without a collision.

`zai-coding-plan` keeps `ZAI_CODING_PLAN_API_KEY`, the variable it has today.

*Alternative: `ZAI_API_KEY` in both.*
Then the two can't be on together: the variable would be absent.

### 7. The README of a provider plugin

It opens with the three bullets of each bundled plugin:

- **Needs on the host:** where the key is, in a store a credential plugin reads.
- **Needs in the sandbox:** the agent binary the profile is for.
- **Declares:** the `profile.yaml`, with its variable and the host and path it's for.

That's all. oshbx hands a secret to OpenShell for a binary, and what the client does with it is the client's.
The README says nothing of the models, the settings or the limits of OpenCode.
The sources of each profile are in “Context”, for whoever maintains them.

### 8. The READMEs of the credential stores point to the plugins, not to every variable

The lists of “Set a credential” in `plugins/keychain-macos/README.md`
and `plugins/secret-service-linux/README.md` show the two variables they show today.
One sentence each says that the README of each provider plugin gives its variable.
A list of six in two files is a third place to forget.

### 9. Tests with the mock, like those of `pass`

- `tests/setup.bats`: “An example to copy” loops over the bundled provider plugins by name,
  with the plugin linked and nothing in the folder.
  The scenarios of the delta follow.
  They run from “A profile of a plugin” and “The plugin is off” to “A copy and the plugin” and “No profile”.
- `tests/bundled-plugins.bats`: “The profile matches the binary” moves here from `tests/bundled-agents.bats`.
  It becomes a loop over a table with a row per plugin, by name and not by a glob.
  `oshbx-github-plugin` plans a `profile.yaml` next to a layer and a hook, which is no provider plugin.
  The `id` is the name of the plugin, and the row gives the variable, the placement, the host, the path and the binary.
  “Nothing else” checks that each directory contains `profile.yaml` and `README.md` alone.
  “Any two on together” collects the variables and checks that none is in two profiles.
  One more test checks that no bundled plugin is named as a bundled agent.
- `tests/plugin-api.bats`: the smallest plugin is a `profile.yaml`.
  The message of a plugin without any of the five files lists the five.
  A plugin named as an agent stops `oshbx`.

## Risks / Trade-offs

- [The new profiles were never linted by a gateway: the mock accepts any file] → `oshbx setup` lints before it imports.
  The CLI alone lints against an active gateway.
  A wrong profile stops the setup before any call to OpenShell.
  The follow-up lints the six files and runs a session per provider on a gateway.
- [`path` is new in the profiles of oshbx.
  A path the client needs outside the declared one is denied.] → It fails closed, and `openshell logs` names the denial.
  The hand check sends one request per provider and reads the log.
- [OpenShell doesn't document two providers bound to one host, `zai` and `zai-coding-plan`.] → The variables differ,
  which avoids the collision that is documented.
  The hand check turns both on.
  If the gateway refuses, the README of each says to keep one on.
- [A provider moves its API, or the agent reads another variable] → A profile is one file, and `oshbx setup` updates it.
- [A user who copied an example turns on the plugin.] → The setup stops and names both files.
  The user deletes the copy.
  The profile of the same `id` is then updated from the file of the plugin.
- [Turning a provider plugin on or off changes the stamp and the layout marker] → Intended:
  `oshbx setup` creates the provider.
  The next start replaces the sandbox, as with a file today.
- [Trade-off: the folder `~/.config/openshell/profiles/` stays.] → A configuration that works keeps working.
  The message of a missing profile gives both ways.

## Migration Plan

- **Order.**
  The change goes on top of the code of `oshbx-keyring-plugin`, which edits the same READMEs.
- **For a user.**
  Everything stays as it is until a provider plugin is turned on.
  One who copied an example deletes the copy when the setup gives both files.
  The profile of the same `id` stays imported and is updated from the plugin.
  A profile in the folder keeps working as before.
- **Rollback.** Revert the commit.
  A profile imported from a plugin stays in OpenShell under its `id`, and the folder of profiles works as it did.
