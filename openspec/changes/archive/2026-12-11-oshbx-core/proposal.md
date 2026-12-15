# Proposal

## Why

oshbx runs an AI coding agent for a git repository inside an OpenShell sandbox: the working tree goes in,
and the agent's work comes back as a merge.
Built around one agent, it gives that agent's plugin the image and the policy alone, so a second agent,
a second base image or two agents sharing one working tree each mean rewriting both.
This change defines oshbx as a public tool.
The user selects the agents and plugins, agents work side by side on one working tree,
and the sandbox image comes in layers.

## What changes

- **Agents are a kind of plugin.**
  An agent registers the command a session runs. oshbx installs every agent that is on in the repository's sandbox,
  and `oshbx claude` picks one for a run.
- **One sandbox per repository, more than one session.** One session per agent.
  A second agent joins a running sandbox without uploading the tree again, and the last session out stops the sandbox.
- **One configuration folder.**
  `${XDG_CONFIG_HOME:-$HOME/.config}/oshbx/` holds `config`, `agents/`, `plugins/` and `bases/`.
  Every directory there is on. oshbx manages no links and has no installer.
- **A default agent.**
  `agent=` in `config`, else the agent alone when one is on.
- **The image is a chain.**
  A base, Alpine, then one layer per agent that is on, then one per plugin that brings a tool.
  The final image is `oshbx-sandbox`.
- **oshbx assembles the policy.**
  The static half comes from the base.
  Each agent and plugin brings its network rules in a `network.yaml`. oshbx lints the result offline
  before it creates a sandbox.
- **A `push_clean` hook.**
  Removals run for every agent and plugin before any install, so two agents can't delete what each other put in.
- **The image's numeric user** replaces a hard-coded uid for the volumes oshbx creates.
- **Bundled:** the OpenCode and Claude Code agents, and the mise, openspec, pass, and skills plugins.
  The first two plugins bring a layer of their own.
- **Either object format of git.**
  - **Either object format of git.** oshbx treats a repository in the SHA-1 object format
    and one in the SHA-256 object format alike: the checkout of the sandbox takes the form of the repository.
- **Repository tooling:** lint and a test suite.

Every capability is new, so nothing is **BREAKING**.

## Capabilities

### New capabilities

- `command-interface`: the words on the command line.
  The specification covers the command a session runs and tells the name of an agent from the name of a directory.
- `configuration`: the one folder oshbx reads and what it validates there.
  The specification also covers how oshbx chooses the default agent
  and how each location resolves through the XDG variables.
- `plugin-api`: how an agent or a plugin extends oshbx.
  The specification covers the directory of an extension and its declarations,
  as well as its hooks and the helpers it may call.
- `sandbox-calls`: how oshbx talks to a sandbox, and the care it takes with everything that comes back from it.
- `sandbox-lifecycle`: the sandbox oshbx keeps for a repository: its name, when it's created, started, replaced,
  stopped, discarded, and listed.
- `sandbox-volumes`: the volumes that remain when a sandbox ends.
  An agent or plugin persists some of them, and the sandbox mounts existing ones.
- `sandbox-image`: the image a sandbox runs from.
  The chain has a base and one layer per agent and per plugin with a tool,
  and the specification says when oshbx builds the chain again.
- `sandbox-policy`: the policy that oshbx assembles from the base and from every agent and plugin. oshbx checks it
  before it creates a sandbox.
- `push`: what goes into the sandbox: the host's branch and working tree, uncommitted edits included.
- `pull`: what comes back: the sandbox's commits and edits as a three-way merge in git's own way.
- `pull-conflicts`: the edits a pull refuses to decide.
  The specification covers the record oshbx keeps of them and the way oshbx waits for the user.
- `pull-recovery`: a pull that didn't finish.
  A write may have stopped or the sandbox may no longer exist.
  The specification also covers how oshbx offers the work again.
- `sessions`: one run of an agent.
  The specification covers the locks that keep commands and sessions apart.
  It also covers agents that share a working tree.
- `extra-checkouts`: checkouts besides the project that a plugin declares. oshbx syncs them in and out like the project.
- `setup`: the profiles oshbx imports or updates, and the credentials of providers.
- `diagnose`: one command that checks every link a session needs and names the fix of each one that fails.
- `bundled-agents`: the OpenCode and Claude Code agents that come with oshbx.
- `bundled-plugins`: the mise, openspec, pass and skills plugins that come with oshbx.
- `portability`: which interpreter each part needs.
  `bash` runs on the host, and POSIX `sh` runs in the sandbox and in the image.
- `verification`: how the repository checks itself, from lint and the test suite to a run against a real gateway.

### Modified capabilities

None.
The specifications come with this change.

## Impact

- **New code:** the `oshbx` entry point, the host side under `lib/oshbx/` and the sandbox side it sends.
  The change also adds the bundled `agents/`, `plugins/` and `bases/`, and `tests/`.
- **Repository tooling:** mise for the development tools and hk for lint.
- **External dependencies:** the `openshell` command and its gateway
  (sandboxes, profiles, providers, policy lint),
  Docker (build, volumes, image inspection), git 2.38 or newer, bash 4.4 or newer, and `jq`.
- **Gateway setting:** mounting volumes needs `allow_driver_config = true` in the gateway's configuration.
  The README gives it.
- **Trust boundary:** the sandbox is where the agent is. oshbx checks everything the agent prints
  and every path it gives before either comes to the host's git or its filesystem.
  The specifications for `sandbox-calls` and `pull-recovery` have those rules.
- **Plugin API:** declarations, hooks and helpers are the contract with plugin writers.
  This change adds a hook, `push_clean`, and changes the agent declaration from “declared once” to “one per agent.”
