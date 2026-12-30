# Introduction

**A CLI wrapper for agents in OpenShell, with plugins and automatic git sync.**

Run oshbx in a git repository.
It starts an agent, such as Claude Code or Codex, in a sandbox, on a copy of your working tree.
The command-line tool of an agent is a harness.
When the session ends, oshbx merges the agent's changes back into your working tree.
It leaves them uncommitted, so you can read the diff before you commit.

oshbx wraps the `openshell` command.
OpenShell runs the sandbox, and [its documentation](https://docs.nvidia.com/openshell/latest/about/overview/) explains
how it works.

- **One sandbox per repository.**
  Every harness you enable on a repository runs in the same sandbox.
- **Harnesses and plugins are directories.**
  Each one brings its own hooks, image layer, and network rules.
- **Changes come back as a three-way merge.** oshbx merges the agent's work into your working tree,
  on top of your own uncommitted changes, and leaves the result uncommitted.

## What happens when you run oshbx

1. `oshbx` brings the repository's sandbox up to date.
   It builds the image again when a layer changed, and it replaces the sandbox when it needs to.
2. It pushes your working tree to the sandbox, uncommitted edits included.
3. The agent runs in the sandbox, in the directory you named.
4. `oshbx` merges the changes back into your working tree when the agent exits.
5. When the last session in the sandbox ends, the sandbox stops.

## What you need

Linux or macOS, OpenShell, and Docker or Podman.
[Install](install.md) lists the requirements in detail.

## Where to go next

| To | Read |
| --- | --- |
| Install oshbx | [Install](install.md) |
| Run a first session | [Quick start](quick-start.md) |
| Know what a session does, and what happens when two share a sandbox | [Sessions](sessions.md) |
| Know what moves between your working tree and the sandbox | [Push and pull](sync.md) |
| Resolve a conflict | [Conflicts](conflicts.md) |
| Look up a command or a setting | [Commands](commands.md), [Configuration](configuration.md) |
| Pick a plugin, or write one | [Bundled plugins](plugins.md), [Writing a plugin](writing-a-plugin.md) |
| Know what the sandbox protects, and what it doesn't | [Security](security.md) |
| Fix a problem | [Troubleshooting](troubleshooting.md) |
| Remove oshbx | [Uninstall](uninstall.md) |
