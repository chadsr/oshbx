# `github` plugin

Use `gh` and `git` on GitHub as you, with the token kept by OpenShell.

- **Needs on the host** a way to give `GH_TOKEN` to `oshbx setup`.
  That can be `pass` with the entry `openshell/GH_TOKEN`, or another plugin that gives credentials.
- **Needs in the sandbox** the base `alpine`, whose package `github-cli` the layer installs.
  On another base the build stops and names the base.
- **Declares** in `plugin.conf` `after_push github_git` and `check_image gh`,
  and brings the profile `github` and a layer.
  `sandbox.sh` defines `oshbx_github_git`, which runs after each push.
  The layer adds to each harness a rule that asks before a write on GitHub.
  It doesn't declare a network rule.

Add the token to `pass` with `pass insert openshell/GH_TOKEN`.

Turn it on with `oshbx plugins enable github`.
The [github](https://chadsr.github.io/oshbx/plugins/github.html) page of the docs has more.

## The ask rules

With the plugin on, each bundled harness asks you before the agent runs one of these commands:

- `git push`, `gh api`, `gh secret set` and `gh workflow run`.
- `gh pr close`, `gh pr comment`, `gh pr create` and `gh pr edit`.
- `gh pr merge`, `gh pr ready`, `gh pr reopen` and `gh pr review`.
- `gh issue close`, `gh issue comment`, `gh issue create` and `gh issue delete`.
- `gh issue edit`, `gh issue reopen` and `gh issue transfer`.
- `gh repo archive`, `gh repo create`, `gh repo delete` and `gh repo edit`.
- `gh repo fork` and `gh repo rename`.
- `gh release create`, `gh release delete` and `gh release upload`.
- `gh gist create`, `gh gist delete` and `gh gist edit`.

A refusal sends nothing to GitHub.
The list is the same in each harness, and a read of `gh` never asks.
A write that the list doesn't name runs without a question.
`gh api` asks before a request that reads too.

Each harness asks in its own way.
Claude Code puts the rule under `permissions.ask`, Codex uses a rule of `prompt-user`,
and OpenCode a statement of policy that denies `experimental.tool.auto`.
The layer copies one file for each into the place its harness reads, and no other plugin holds these rules.

### The limits of the rules

The rules match the start of a command.
`git -C dir push`, `env git push` and `/usr/bin/gh pr create` start with another word, and the rules don't match them.
They miss a command with its flags ahead of the verb, as `gh --repo owner/name pr create`, and a script that wraps `gh`.
In Codex a rule applies to a command of plain words alone, and `git push 2>&1` doesn't ask there.
The token is the limit there, so it stays fine-grained.
