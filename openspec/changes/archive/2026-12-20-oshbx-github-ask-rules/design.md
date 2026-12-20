# Design

## Context

- See `proposal.md` for the motivation.
- The change builds on:
  - **The freedom of the agent.**
    `oshbx-harness-freedom` is archived.
    Each bundled harness acts without asking.
    Claude Code runs in `bypassPermissions`,
    Codex with `sandbox_mode = "danger-full-access"` and `approval_policy` at its default,
    and OpenCode on the permissions of its agents.
    The bundled configuration asks before nothing, and `The settings oshbx may set` limits what oshbx puts in it.
  - **The fixed list of MCP servers.**
    `oshbx-plugin-docker-mcp` is archived.
    Each harness takes its MCP servers from a list that a script of its plugin writes out of `/etc/<harness>/mcp`.
    The script is `mcp-list`, installed as `/usr/local/lib/oshbx/mcp-list-<harness>`.
    For Codex it writes the identity of each server into `requirements.toml`,
    after a marker and in the place of what an earlier run wrote.
    A plugin that adds a server drops a file in the directory and runs every script it finds.
    The README of each harness gives the `RUN` line.
  - **The github plugin.**
    `oshbx-github-plugin` is archived.
    `plugins/github` has a profile, a layer and a `push_post` hook, and five files.
- **What each harness reads.**
  The place where each harness keeps a rule that asks is the place a plugin adds one:
  - Claude Code merges `managed-settings.json`, then every `*.json` of `/etc/claude-code/managed-settings.d/`.
    Lists combine.
    A rule under `permissions.ask` asks in `bypassPermissions`, and an `allow` doesn't lift it:
    its documentation lists the tools matched by an explicit ask rule among the actions no mode auto-approves.
    An `allow` doesn't win over a rule that asks, and a rule has no pattern of exception: a lookahead never matches.
  - Codex reads `requirements.toml` of `/etc/codex` as its managed requirements,
    and a rule of another layer doesn't override what it demands (`codex-rs/core/src/exec_policy.rs`).
    A `[[rules.prefix_rules]]` there takes a `pattern` of tokens, each a table with one `token`, and `prompt-user`,
    which asks for a fresh decision each time.
    Of the rules that match a command the most restrictive decides, `allow` is rejected in `requirements.toml`,
    and a pattern has no wildcard (`codex-rs/execpolicy-rules/src/policy.rs`).
    Codex rejects a bare string in `pattern` and stops at its start (`codex-rs/config/src/requirements_exec_policy.rs`).
    Codex applies a rule to a command of plain words alone.
    With a redirect or a variable it checks the whole `bash -lc …` as one command,
    and a rule on the words inside doesn't match
    (`codex-rs/shell-command/src/bash.rs`, `codex-rs/core/src/exec_policy.rs`).
    The `*.rules` files of the user and of the project take precedence over the ones of `/etc/codex/rules/`,
    and the checkout is a project.
  - OpenCode reads `opencode.json` and `opencode.jsonc` of `/etc/opencode`, and no third file.
    The second is the bundled configuration, and the first is what `mcp-list` writes.
    Their `policies` are statements of `action`, `resource` and `effect`, with `allow` or `deny`.
    A policy that loads earlier takes precedence over a later one,
    and the system file loads before the files of the host and of a project.
    A statement with the action `experimental.tool.auto` and the effect `deny` makes OpenCode ask
    for a fresh decision each time, which no "Allow always" satisfies (`packages/core/src/managed-policy.ts`).
    A trailing `*` matches the command alone (`packages/core/src/util/wildcard.ts`).
- **The order of the layers.** oshbx builds them in name order: `claude`, `codex`, `docker-mcp`, `github`, …,
  `opencode`.
  Each harness runs its own script in its layer.
  `codex` sorts before `github` and `opencode` after it,
  and each of the two puts the file of `github` where the script of that harness reads it.
- **The versions.**
  The change targets the latest release of each harness and moves each pin that is behind.
  OpenCode goes from 2.5.1 to 2.6.4 and Claude Code from 2.1.347 to 2.1.353.
  Codex is at its latest, 0.179.0.
  The facts of this design come from the source and the documentation at those releases.
  The files it reads in OpenCode are the same at 2.5.1 and 2.6.4.

The requirements are in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- The same commands ask in each harness, and the configuration of the host or of a project can't lift the rule.
- A session that reads on GitHub runs without a question.
- A plugin that comes later adds a rule the same way, with no change to a harness.
- No script beyond the ones that exist.
- The rules are read and verified on the latest release of each harness.

**Non-Goals:**

- A rule that an agent set on getting past can't pass.
  See Risks.
- A change to the fixed list of MCP servers.
- Every command of `gh` that writes on GitHub.
  The list keeps to the ones a session runs most.

## Decisions

### 1. The plugin asks, and doesn't deny

A rule of the plugin makes the harness ask, and a refusal sends nothing to GitHub.

*Alternative:* `deny`.
The plugin would be read-only for `git`, and nearly so for `gh`.
A user who turns it on wants a pull request made, under a checkpoint.

### 2. What asks

`git push`, and 30 commands of `gh` that write on GitHub:

| Command | With |
| --- | --- |
| `gh pr` | `close`, `comment`, `create`, `edit`, `merge`, `ready`, `reopen`, `review` |
| `gh issue` | `close`, `comment`, `create`, `delete`, `edit`, `reopen`, `transfer` |
| `gh repo` | `archive`, `create`, `delete`, `edit`, `fork`, `rename` |
| `gh release` | `create`, `delete`, `upload` |
| `gh gist` | `create`, `delete`, `edit` |
| `gh api`, `gh secret set`, `gh workflow run` | |

The same list asks in each harness.
Reads of `gh` never ask, and a session that reads on GitHub runs without a question.
Claude Code and OpenCode still ask for a command of the list with a redirect or a variable, where Codex lets it run,
as the risk below says.
`gh api` asks before a request that reads too, because it reaches every write of the REST API.
A command with its flags ahead of the verb, as `gh --repo owner/name pr create`, doesn't ask,
because the rule matches the first word alone.

*Alternative:* all of `gh` asks, and OpenCode allows each read.
Claude Code lets a rule that asks win over an `allow` and has no pattern of exception,
and Codex takes the most restrictive rule that matches and rejects `allow` in `requirements.toml`,
so in the two `gh` would ask as a whole, a read too.
In OpenCode the reads need a list of 86 commands that follows each release of `gh`.
At 2.106.0 `gh` has 99 commands that write on GitHub and 22 that write to the machine.

### 3. One file for each harness under `image/`, named as the fragments of `docker-mcp`

| Harness | File of the plugin | The layer copies it to | Who applies it |
| --- | --- | --- | --- |
| Claude Code | `github.claude.json` | `/etc/claude-code/managed-settings.d/github.json` | Claude Code merges it |
| Codex | `github.codex.toml` | `/etc/codex/ask/github.toml` | `mcp-list-codex` writes `requirements.toml` |
| OpenCode | `github.opencode.json` | `/etc/opencode/ask/github.json` | `mcp-list-opencode` writes `opencode.json` |

The `Dockerfile` copies the three and runs the line that runs every script of the fixed list.
It reads the configuration of Codex back after that.
The layer of `github` runs the script of Codex on its file, and the layer of OpenCode runs its own.
A harness that is off gets a file in a directory that nothing reads, and root owns it.

### 4. Claude Code reads its file itself

`managed-settings.d/` is a place a layer extends with already, and the file holds `permissions.ask`.
Claude Code applies the file itself, and oshbx doesn't add a script for it.

### 5. Codex gets its rules through `mcp-list`

The script reads the `*.toml` files of `/etc/codex/ask`, each holding tables `[[rules.prefix_rules]]` alone.
Codex stops at its start on a file it can't read, and the script stops the build when a file has another table.
It writes the tables at the end of `requirements.toml`, under their own marker,
after the identities of the fixed list and in the place of what an earlier run wrote.
The rule has a `pattern` of tokens and the decision `prompt-user`, which asks for a fresh decision each time.
After the scripts, the layer of a plugin that adds a rule reads the configuration back, as the layer of Codex does.
`codex app-server --print-startup-config` loads `requirements.toml` and exits with status 1 on a file Codex can't read.
It runs without a login.
The script keeps its name, as in decision 6.

*Alternative:* a `.rules` file in `/etc/codex/rules/`, read by Codex itself.
The agent can lift it.
The rules of the user and of the project take precedence over it, and the checkout is a project.
*Alternative:* `--ignore-rules` on the line that starts Codex, which makes Codex skip those two layers.
It takes the rules of the host away too, and whether the interactive command takes it isn't checked.

### 6. OpenCode gets its rules through `mcp-list`

The script reads the `*.json` files of `/etc/opencode/ask`, each an array of statements.
It checks that a file is an array as it checks that a server is an object, and the build stops otherwise.
It writes the statements at the end of the `policies` it writes already,
and it makes the directory as it makes `/etc/opencode/mcp`.
The script keeps its name, because a new one would touch every harness layer, with its tests and its docs.

*Alternative:* a rule of `permissions` with `effect: ask` in `opencode.json`.
The rules of an agent come after the global ones, and a project that sets the rules of an agent lifts it.
*Alternative:* a plugin of OpenCode in JavaScript, on the event of a permission.
It needs node in the image.
*Alternative:* the layer of `github` replaces `opencode.jsonc`.
That copy of the bundled configuration goes stale when oshbx changes its file.

### 7. The statement of OpenCode asks each time

A statement with `experimental.tool.auto` and `deny` makes OpenCode ask for a fresh decision each time,
in the place where the configuration of the host or of a project can't lift it.
It's the only form that does both: `policies` take `allow` and `deny` alone,
and a rule of `permissions` sits below the rules of an agent.

### 8. The tests read files and run the scripts of Codex and of OpenCode on a copy

`tests/bundled-harnesses.bats` gets the scenarios of the place with fragments of its own.
`tests/bundled-plugins.bats` reads the three files of the plugin and derives what each contains from one list,
the commands that ask.
`tests/image.sh` checks the final image in CI.
The directories belong to root, and each file equals the one of its plugin.
The test also checks that `requirements.toml` and `opencode.json` end with the rules of the plugin.
Whether a harness asks is the check of the maintainer in a session, as it is for the `rm` prompt of Claude Code.

### 9. The pins move with the change

The change moves OpenCode to 2.6.4 and Claude Code to 2.1.353.
The rules were read at those releases, and the image test runs on them.
The image of OpenCode is pinned by digest, and the layer of Claude Code by the exact version of its four packages.
The sandbox where the change was planned can't reach `ghcr.io`, so the digest of 2.6.4 comes from a machine that can.
Codex stays at 0.179.0, which is the latest.

*Alternative:* leave the pins to Renovate and verify the rules on 2.5.1 and 2.1.347.
The rules would run on builds that nobody read them in.

## Risks / Trade-offs

- [A harness releases a newer build before the merge] → The follow-up runs on the pins of the tree at that time,
  and a difference shows there.
- [Codex stops at its start on a file it can't read] → The layer of a plugin
  that adds a rule reads the configuration back with `codex app-server --print-startup-config`.
  The script stops the build when a file has a table other than `[[rules.prefix_rules]]`.
- [A rule matches the first words of a command] → `git -C dir push`, `env git push`,
  `/usr/bin/gh pr create` or a script that wraps `gh` pass.
  The token is the limit here too.
- [`experimental.tool.auto` has `experimental` in its name] → The follow-up runs the rule on 2.6.4.
  A rename in a later version shows in the image test of that version, since OpenCode reads the file at each start.
- [The permissions page of OpenCode shows a `policies` entry with `permissions` in it] → The schema takes a statement
  alone, which is the form the fixed list writes already.
- [`plugins/codex/README.md` says Codex puts a command it flags to the user] → The source of Codex approves a shell
  command up front when nothing restricts its filesystem, as `danger-full-access` does.
  The follow-up tries `rm -rf` in a session, and where Codex doesn't ask,
  it makes the README and its page say that a rule of a plugin is what asks.
- [A question stops a session that nobody attends] → A session that writes on GitHub is one that somebody attends,
  and one that only reads never sees a question.
- [A write that the list doesn't name runs without a question] → The list has the writes that a session runs most,
  as `gh pr create` and `gh repo fork`.
  A command goes into the list of the tests and the three files follow.
  The token is the limit here too.
- [Codex applies a rule to a command of plain words alone] → `git push 2>&1` doesn't ask in Codex,
  as `rm -rf` with a redirect doesn't either.
  The README of the plugin says so.
  A rule for `bash` would ask for every command with a redirect.
- [The agent plants a rule in its HOME] → Each harness removes what the agent may have planted at every push.
  The files of this change are under `/etc` and belong to root, and the rules of Codex sit in `requirements.toml`,
  above every rule the agent may plant.
- [Turning the plugin on or off replaces the sandbox] → As for any layer, the image changes,
  and the next start replaces the sandbox after its pull.
