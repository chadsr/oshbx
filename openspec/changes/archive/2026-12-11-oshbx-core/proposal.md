# Proposal

## Why

oshbx runs an AI coding agent for a git repository inside an OpenShell sandbox: the working tree goes in,
and the agent's work comes back as a merge.
Built around exactly one agent, it gives that agent's plugin the image and the policy alone, so a second agent,
a second base image or two agents sharing one working tree each mean rewriting both.
This change defines oshbx as a public tool: agents and plugins the user selects,
several agents side by side on one working tree, and a sandbox image built in layers.

## What Changes

- **Agents are a kind of plugin.**
  An agent registers the command a session runs.
  Every agent that is on is installed in the repository's sandbox, and `oshbx claude` picks one for a run.
- **One sandbox per repository, several sessions.** One session per agent.
  A second agent joins a running sandbox without uploading the tree again, and the last session out stops the sandbox.
- **One configuration folder.**
  `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds `config`, `agents/`, `plugins/` and `bases/`.
  Every directory there is on. oshbx manages no links and ships no installer.
- **A default agent.**
  `agent=` in `config`, else the only agent when exactly one is on.
- **The image is a chain.**
  A base, Alpine, then one layer per agent that is on, then one per plugin that brings a tool.
  The final image is `oshbx-sandbox`.
- **The policy is assembled.**
  The static half comes from the base.
  Each agent and plugin brings its network rules in a `network.yaml`.
  The result is linted offline before a sandbox is created.
- **A `push_clean` hook.**
  Removals run for every agent and plugin before any install, so two agents can't delete what each other put in.
- **The image's numeric user** replaces a hard-coded uid for the volumes oshbx creates.
- **Bundled:** the OpenCode and Claude Code agents, and the mise, openspec, pass, and skills plugins.
  The first two plugins bring a layer of their own.
- **Either object format of git.**
  A repository in the SHA-1 or in the SHA-256 object format is worked with alike:
  the checkout of the sandbox takes the form of the repository.
- **Repository tooling:** lint and a test suite.

Every capability is new, so nothing is **BREAKING**.

## Capabilities

### New Capabilities

- `command-interface`: the words on the command line, which are commands, which name an agent, which name a directory,
  and how a run ends.
- `configuration`: the one folder oshbx reads, what it validates there, how the default agent is chosen,
  and how every location resolves through the XDG variables.
- `plugin-api`: how an agent or a plugin extends oshbx: its directory, its declarations,
  its hooks and the helpers it may call.
- `sandbox-calls`: how oshbx talks to a sandbox, and the care it takes with everything that comes back from it.
- `sandbox-lifecycle`: the sandbox oshbx keeps for a repository: its name, when it's created, started, replaced,
  stopped, discarded, and listed.
- `sandbox-volumes`: what outlives a sandbox: the volumes an agent or plugin persists,
  and the existing volumes it mounts.
- `sandbox-image`: the image a sandbox runs from: a base, one layer per agent and per plugin with a tool,
  and when the chain is built again.
- `sandbox-policy`: the one policy file oshbx assembles from the base and from every agent and plugin,
  checked before a sandbox is created.
- `push`: what goes into the sandbox: the host's branch and working tree, uncommitted edits included.
- `pull`: what comes back: the sandbox's commits and edits as a three-way merge in git's own way.
- `pull-conflicts`: the edits a pull refuses to decide, how they're recorded, and how oshbx waits for the user.
- `pull-recovery`: a pull that didn't finish, a write that stopped, a sandbox that is gone,
  and how the work is offered again.
- `sessions`: one run of an agent, the locks that keep commands and sessions apart, and several agents side by side.
- `extra-checkouts`: checkouts besides the project that a plugin declares, synced in, and out like the project.
- `setup`: the profiles oshbx imports or updates, and the providers that hold their credentials.
- `diagnose`: one command that checks every link a session needs and names the fix of each one that fails.
- `bundled-agents`: the OpenCode and Claude Code agents that ship with oshbx.
- `bundled-plugins`: the mise, openspec, pass and skills plugins that ship with oshbx.
- `portability`: which interpreter each part needs: bash on the host, POSIX sh in the sandbox, and in the image.
- `verification`: how the repository checks itself: lint, the test suite and a run against a real gateway.

### Modified Capabilities

None.
No specification exists yet.

## Impact

- **New code:** the `oshbx` entry point, the host side under `lib/oshbx/`, the sandbox side it sends,
  the bundled `agents/`, `plugins/` and `bases/`, and `tests/`.
- **Repository tooling:** mise for the development tools and hk for lint.
- **External dependencies:** the OpenShell CLI and its gateway (sandboxes, profiles, providers, policy lint), Docker
  (build, volumes, image inspection), git 2.38 or newer, bash 4.4 or newer, and `jq`.
- **Gateway requirement:** mounting volumes needs `allow_driver_config = true` in the gateway's configuration.
  The README names it.
- **Trust boundary:** the sandbox is where the agent is.
  Everything it prints, and every path it names, is checked before it reaches the host's git or its filesystem.
  The specifications for `sandbox-calls` and `pull-recovery` carry those rules.
- **Plugin API:** declarations, hooks and helpers are the contract with plugin writers.
  This change adds a hook, `push_clean`, and changes the agent declaration from “declared once” to “one per agent.”
