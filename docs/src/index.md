# Introduction

**An opinionated CLI wrapper for agents in OpenShell.
It has plugins, and it syncs git work on its own.**

Run oshbx in a git repository.
It starts an agent, such as Claude Code or Codex, in a sandbox, on a copy of your working tree.
The command-line tool of an agent is a harness.
When the session ends, it merges the changes of the agent back into your working tree.
The changes come back uncommitted, so you read them before you commit.

oshbx wraps the `openshell` command.
OpenShell runs the sandbox, and [its documentation](https://docs.nvidia.com/openshell/latest/about/overview/) explains
how it works.

- **One sandbox per repository**, shared by the harnesses you enable.
- **Harnesses and plugins are directories** that bring their own hooks, image layer, and network rules.
- **Changes come back as a three-way merge**, uncommitted, on top of your own uncommitted work.

## What happens when you run oshbx

1. `oshbx` brings the sandbox of the repository up to date.
   It builds the image when a layer changed, and it replaces the sandbox when it must.
2. It pushes your working tree to the sandbox, uncommitted edits included.
3. The agent runs in the sandbox, in the directory you named.
4. `oshbx` merges the changes back into your working tree when the agent exits.
5. When the last session on the sandbox ends, the sandbox stops.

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
