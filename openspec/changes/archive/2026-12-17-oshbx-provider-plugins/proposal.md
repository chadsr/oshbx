# Proposal

## Why

A user who wants the Anthropic API for `claude`, or the Z.ai coding plan for `opencode`, has to copy a profile by hand.
The copy goes out of the tree of oshbx into `~/.config/openshell/profiles/`, and doesn't follow an update of oshbx.
Every other choice a user makes, the agents and the tools, is a plugin that `oshbx plugins enable` turns on and off.
A provider is the last piece that isn't.

A provider of the user's own is also the one piece written from scratch.
That is a profile against the schema of OpenShell and the contract of the client.
The key of Anthropic goes in a header that the example of Z.ai doesn't show.
The tree of oshbx has a profile for two providers.
The agent of OpenCode reads a dozen more by default.

## What Changes

- **A plugin may bring a provider profile.**
  A plugin with a `profile.yaml` loads with that file alone.
  `oshbx setup` reads it with the profiles of `~/.config/openshell/profiles/`, so it's linted, imported,
  given its credentials and attached to each sandbox as a copied one is today.
- **Bundled provider plugins.**
  `plugins/anthropic` and `plugins/zai-coding-plan` hold the profiles that `examples/profiles/` held.
  `plugins/openai`, `plugins/opencode-console`, `plugins/ollama-cloud` and `plugins/zai` hold profiles.
  They are written from the profile of OpenAI that OpenShell publishes.
  They also come from the source of OpenCode 2.5.1, the version of the bundled agent.
  `opencode-console` is one profile for the models of the OpenCode Console and for every plan of OpenCode Go.
  Both read one variable at one prefix.
  Each has a profile and a README, and it doesn't declare a hook, a layer, a volume or a network rule.
  `oshbx plugins enable anthropic` takes the place of the copy.
- **A plugin doesn't share a name with an agent.** oshbx keeps a directory, the hooks and the credentials by name,
  so a plugin named as an agent that is on would take its place.
  It stops oshbx now.
  The provider of OpenCode is `opencode-console`, next to the agent `opencode`.
- **Each profile binds its key to the paths of its API alone** where the host serves more than that API.
  Any two profiles are on together, since each has a variable of its own.
  The new profiles didn't run on a gateway while this was planned.
  A check by hand is a task, and it's in the follow-up.
- **`examples/profiles/` goes.**
  A provider of the user's own is a plugin directory with a `profile.yaml`.
  A file in `~/.config/openshell/profiles/` stays a profile too, and a copied one keeps working.
- **The setup stops on two profiles with one `id`** and gives each file.
  OpenShell keeps the last one alone, and a user who copied `anthropic.yaml` has two once the plugin is on.
- **The messages of a missing profile name the two ways to get one**: a plugin to turn on, or a file to copy.

Nothing is **BREAKING**.
Each command stays as it is for a configuration that works today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `plugin-api`: a plugin may be a `profile.yaml` alone, and no plugin has the name of an agent that is on.
- `setup`: the profiles are those of the folder and the `profile.yaml` of each plugin that is on,
  and two with one `id` stop the setup.
- `bundled-plugins`: the six provider plugins with what each declares, and the rule that no variable is in two of them.
- `bundled-agents`: the profile of the Claude Code agent is the `anthropic` plugin, and the README of the agent says so.
- `diagnose`: with no profile, the fix gives the two ways to get one.
- `packaging`: the tree of a tag has no `examples/`.

## Impact

- **Code:** `lib/oshbx/plugin.sh` (`profile.yaml` is a file of a plugin, and a plugin named as an agent stops oshbx).
  It is also `lib/oshbx/setup.sh` (the list of the profiles, the check on the ids, a message),
  and one message each in `lib/oshbx/diagnose.sh` and `lib/oshbx/lifecycle.sh`.
  No command, completion or dependency is added.
- **Tree:** `examples/profiles/anthropic.yaml` becomes `plugins/anthropic/profile.yaml`
  and `examples/profiles/zai-coding-plan.yaml` becomes `plugins/zai-coding-plan/profile.yaml`.
  `plugins/openai`, `plugins/opencode-console`, `plugins/ollama-cloud` and `plugins/zai` are new,
  each with a `README.md`.
- **Tests:** `tests/setup.bats`, `tests/plugin-api.bats`, `tests/bundled-plugins.bats`,
  `tests/bundled-agents.bats` and `tests/diagnose.bats`.
- **Docs:** `README.md`, `docs/reference.md`, `agents/opencode/README.md`, `agents/claude/README.md`,
  and one sentence each in `plugins/keychain-macos/README.md` and `plugins/secret-service-linux/README.md`.
- **OpenShell:** the way oshbx hands it a profile doesn't change.
  Each profile is linted, imported and updated, each credential goes as `--credential NAME` through the environment,
  and a sandbox receives a placeholder and never the key.
  The profiles of `openai`, `opencode-console`, `ollama-cloud` and `zai` are new to it,
  and three of them carry a `path`.
  The CLI 0.1.12 lints a profile only against an active gateway, and none is configured where this was planned.
- **Order:** the code of `oshbx-keyring-plugin` is committed.
  It edits the same table and snippet of `README.md` and `agents/claude/README.md`.
  This change edits them as they are.
