# Introduction

**An opinionated command-line wrapper for agents in OpenShell that adds plugins and automatic git sync.**

oshbx wraps the `openshell` command.
It pushes your git working tree into a sandbox and starts one or more agents there.
When the session ends, it merges the changes of the agents back into your working tree.

- **One sandbox per repository**, shared by the harnesses you enable.
- **Harnesses and plugins are directories** that bring their own hooks, image layer, and network rules.
- **Changes come back as a three-way merge**, uncommitted, on top of your own uncommitted work.

## A session in five steps

1. `oshbx` brings the sandbox of the repository up to date.
   It builds the image when a layer changed, and it replaces the sandbox when it must.
2. It pushes your working tree to the sandbox, uncommitted edits included.
3. The agent runs in the sandbox, in the directory you named.
4. When the agent exits, `oshbx` merges the changes back into your working tree.
5. When the last session on the sandbox ends, the sandbox stops.

## Where to go next

- [Install](install.md) oshbx and [start your first session](quick-start.md).
- Read about [sessions](sessions.md), [pushes and pulls](sync.md), and [conflicts](conflicts.md).
- Look up a [command](commands.md) or a [setting](configuration.md).
- Pick a [bundled plugin](plugins.md), or [write your own](writing-a-plugin.md).
- Fix a problem in [Troubleshooting](troubleshooting.md), or [uninstall](uninstall.md).
