# Design

## Context

- Codex has no official image.
  It is published on npm as `@openai/codex`, a Node shim, with a platform package per target as optional dependencies:
  `@openai/codex@0.179.0-linux-x64` and `@openai/codex@0.179.0-linux-arm64` for Linux.
  Each platform package is `vendor/<triple>/` with `bin/codex`, `bin/codex-code-mode-host`, `codex-path/rg`,
  `codex-resources/bwrap` and `codex-package.json`.
  The Linux binaries are static and built for musl, so the libc of the base doesn't matter.
- The shim of npm finds the binary of the platform package,
  sets `CODEX_MANAGED_PACKAGE_ROOT` and replaces itself with the binary.
  Without node in the image, the layer needs something else in its place.
- `codex --version` prints `codex-cli 0.179.0` on Alpine 3.25 for x86_64,
  with a warning when `CODEX_HOME` doesn't exist.
  `codex doctor` reports the package root, the search command (`rg`) and the state files, and exits 0 without a network.
- Codex reads its configuration in layers, from the lowest: `/etc/codex/config.toml`, the `config.toml` of `CODEX_HOME`,
  the one of the project, and the flags of the command line.
  Above all of them are `/etc/codex/managed_config.toml`, which takes the keys of `config.toml`,
  and `/etc/codex/requirements.toml`, which an admin sets and a user can't override.
  Each of the two is one file at a fixed path.
- `CODEX_HOME` is where Codex keeps `config.toml`, `AGENTS.md`, `auth.json`, `sessions/`,
  `history.jsonl` and its SQLite state.
  It has to exist.
- Codex reads the key from `CODEX_API_KEY` or from `auth.json`.
  It notices `OPENAI_API_KEY` only to prefill a field of its sign-in screen.
  With a key it calls `https://api.openai.com/v1`.
- The sandbox of Codex needs a user namespace, which the sandbox of OpenShell doesn't give, so it can't start there.
- With no trust saved, the TUI of Codex shows a dialog on trusting the folder of a project,
  and saves the answer in the `config.toml` of `CODEX_HOME`.
- `oshbx-plugin-groups` makes a harness a plugin of `plugins/`, which its `plugin.sh` registers with `oshbx_harness`.
  The spec of OpenCode and Claude Code is `bundled-harnesses`.
- The docs are pages under `docs/src/`: `plugins.md` holds the table of what's bundled,
  and a page stands for each plugin under `docs/src/plugins/`, listed in `SUMMARY.md`.
- `oshbx-harness-freedom` sets what the bundled configuration of a harness may hold,
  in requirements of `bundled-harnesses` that say each bundled harness.

## Goals / Non-Goals

**Goals:**

- Codex as a bundled harness that meets the same requirements as OpenCode and Claude Code.
- One way to pin the release for both architectures, with renovate keeping them together.
- Nothing set beyond the kinds of setting of `oshbx-harness-freedom`.

**Non-Goals:**

- A ChatGPT sign-in: `network.yaml` lets Codex reach `api.openai.com` alone.
- Turning off the daemon of Codex, or changing its approvals.

## Decisions

### 1. The layer keeps the tree of npm and puts a small wrapper at `/usr/local/bin/codex`

The package stage runs `npm ci` on the two platform packages.
The final stage copies `vendor/<triple>/` of the package that matches `uname -m` to `/usr/local/lib/codex`
and proves the binary with `--version`.
The wrapper is three lines of `sh`.
It sets `CODEX_MANAGED_PACKAGE_ROOT` as the shim of npm does, it maps the key
(decision 5), and it `exec`s `/usr/local/lib/codex/bin/codex`.

Codex looks for `rg`, `bwrap` and `codex-code-mode-host` in its package.
The binary alone would lose them, and the base has no `rg`.
Since the binary is static, the layer runs on any base, whatever its libc.

With the tree as `npm ci` lays it out, `codex doctor` on 0.179.0 for x86_64 reports the search command as bundled:
it finds `codex-path` next to the binary.

*Alternative:* the binary alone at `/usr/local/bin/codex`, as the installer of the GitHub releases does.
It leaves the file search without `rg`.

*Alternative:* `npm install -g @openai/codex` in the image.
That keeps node in the image at runtime, which the layer of OpenCode refuses as well.

### 2. Two packages, pinned by integrity, one per architecture

`image/package.json` lists the two platform packages as optional dependencies, the way `@openai/codex` does.
`npm ci` installs the one that matches the build and skips the other.
The Claude Code layer forces its four packages through an `.npmrc` because it picks by libc as well.
Here that file isn't needed.
`renovate.jsonc` groups the two, since they have to be the same release.

*Alternative:* the tarballs of the GitHub release, by digest.
They would need a download and a checksum in the `Dockerfile`, and renovate wouldn't see them.

### 3. One volume, at `CODEX_HOME`

`oshbx_persist /sandbox/.local/share/codex codex` and `readonly CODEX_HOME` in `/etc/profile.d/codex.sh`,
as the Claude Code harness does with `CLAUDE_CONFIG_DIR`.
The layer creates the directory for uid 1000,
since `CODEX_HOME` has to exist and `codex --version` warns otherwise in the check of the image.

*Alternative:* `~/.codex`, the default of Codex.
The agent could replace it, and oshbx couldn't tell a planted file from a file of the harness.

### 4. The settings, by kind

| Kind | Setting | Where | What fails without it |
| --- | --- | --- | --- |
| Freedom | `sandbox_mode = "danger-full-access"` | `/etc/codex/managed_config.toml` | The sandbox of Codex can't start in the sandbox, so each command would fail. |
| Pinned image | `check_for_update_on_startup = false`, `[analytics] enabled = false`, `[feedback] enabled = false` | `/etc/codex/managed_config.toml` | Codex would try to reach the hosts of its update check and of its telemetry, which the policy blocks. |
| Pinned image | `[features] in_app_updates = false` | `/etc/codex/requirements.toml` | `codex update` would try to replace a binary the image pins. |
| Needs to work | `additional_developer_instructions` | `/etc/codex/requirements.toml` | The agent wouldn't know how work returns. |
| Needs to work | `CODEX_HOME` | `/etc/profile.d/codex.sh` | The sessions would stay in the sandbox. |
| Needs to work | `CODEX_API_KEY` from `OPENAI_API_KEY` | the wrapper | Codex would say that nobody is signed in. |

- `managed_config.toml` is the home of `sandbox_mode`,
  since it applies over the `config.toml` of the user and of the copy from the host.
  `requirements.toml` could allow that mode alone, but a different value of the user would then bring a notice.
- `approval_policy` stays at its default.
  `never` refuses the commands Codex flags, such as `rm` with a force flag,
  where the default puts the question to the user at the terminal.
- The daemon (`daemon_auto_start`), the login method, the web search and the rest stay as Codex has them.
  Each is plumbing or a choice of the user, and oshbx doesn't enforce a policy.

### 5. The key goes from `OPENAI_API_KEY` to `CODEX_API_KEY` in the wrapper

The `openai` plugin gives the placeholder as `OPENAI_API_KEY`.
A profile declares one variable, and the variable of the OpenAI API is `OPENAI_API_KEY`.
The wrapper exports `CODEX_API_KEY` when it's unset and `OPENAI_API_KEY` is there.
Codex then sends it as a Bearer token.

*Alternative:* a second variable in the profile.
That would be easy to add.
The requirement "One variable a profile" forbids it.

### 6. A push marks the checkout as trusted

`push_post` copies `config.toml`, `AGENTS.md` and `skills` from the host.
Then it appends `[projects."<checkout>"] trust_level = "trusted"` to the copy
when the path of the checkout isn't in the file yet.
The copy replaces `config.toml` at each push, and the TUI saves its trust there.
Without the line, Codex would ask at each session.
Claude Code asks once per sandbox, since its answer is stored in a file oshbx doesn't replace.

Trust is read from the source of Codex, not from a run: the lookup goes through the layers outside the project,
which include the `config.toml` of `CODEX_HOME`.

`auth.json` stays out of the copy.
The key comes from the profile, and the file of the host is a credential.

### 7. The instructions go into `requirements.toml` at the build

Codex has no `/etc/codex/AGENTS.md`.
The admin-owned place for instructions is `additional_developer_instructions` in `requirements.toml`.
The `Dockerfile` writes that file at the build with the content of `lib/oshbx/sandbox.AGENTS.md` in a TOML literal
string.
The instructions keep one source, as for the other agents.

### 8. `network.yaml` gives `api.openai.com` to the binary

The endpoint of the OpenAI API, for `/usr/local/lib/codex/bin/codex`, which is the binary that connects.
The hosts of the update check and of the telemetry stay out, and the settings of decision 4 keep Codex from trying them.

### 9. The layer proves its configuration at the build

`codex app-server --print-startup-config --strict-config` loads the configuration,
fails on an unknown key and starts nothing.
The `Dockerfile` runs it once the files are in place.
Of the two files of the layer, the check covers `managed_config.toml` alone.
`requirements.toml` is read without that check, so an unknown key there is dropped.

## Risks / Trade-offs

- [The daemon of Codex may run a copy of the binary from under `CODEX_HOME`.
  The profile gives the key to `/usr/local/lib/codex/bin/codex` alone.] → A session with the daemon on would show it.
  If the copy sends the request, the profile and `network.yaml` need that path too.
- [The wrapper stands between the user and the binary.] → It is three lines of `sh` with an `exec`.
  Signals, the terminal and the exit status pass through.
- [The trust of the checkout is read from source.] → The tests check the line the hook writes,
  not its effect in a session.
  If the line fails there, Codex asks at each session whether to trust the folder.
- [Codex moves fast: 0.179.0 came out the day before this change.] → The pin is by integrity,
  and renovate groups the two packages.
- [An `ask` or approval rule in the `config.toml` of the host applies in the sandbox.] →
  That is the configuration of the user, as for Claude Code.
