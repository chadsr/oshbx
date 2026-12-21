# `github` plugin

Use `gh` and `git` on GitHub as you, with the token kept by OpenShell.

- **Needs on the host** a way to give `GH_TOKEN` to `oshbx setup`.
  That can be [pass](pass.md) with the entry `openshell/GH_TOKEN`, or another plugin that gives credentials.
- **Needs in the sandbox** the base `alpine`, whose package `github-cli` the layer installs.
  On another base the build stops and names the base.
- **Declares** the profile `github`, a layer, and the `push_post` hook.
  The layer adds to each harness a rule that asks before a write on GitHub.
  It doesn't declare a network rule.

## The profile

`profile.yaml` gives `GH_TOKEN` to `/usr/bin/gh` and `/usr/bin/git` as `auth_style: bearer`
for the `authorization` header, at `api.github.com` and `github.com`.
The agent has read-write access to both.
It can push, and it can change pull requests and issues.

The value goes to OpenShell, which keeps it and hands the agent a placeholder.
It never enters a sandbox.
Other processes can't connect to either host.
`uploads.github.com`, raw files, and releases aren't in the profile.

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

## Set a credential

Add the token to `pass`:

```sh
pass insert openshell/GH_TOKEN
```

Use a fine-grained token, and limit it to the repositories you pick.

> [!CAUTION]
> An agent acts on GitHub as you there, and the content of a repository can make it act, as on a host.

## Git

After each push, the plugin runs `gh auth setup-git` in the sandbox,
so git takes its credential for `https://github.com` from `gh`.
The sandbox has no SSH key.
The plugin also makes git read `git@github.com:` and `ssh://git@github.com/` as `https://github.com/`.

The checkout in the sandbox has the `origin` of the repository on the host.
Its URL leaves out the user and the password.
`gh` reads the repository from it.

Where `gh auth setup-git` fails, oshbx warns.
The push goes on.
Run `gh auth setup-git` inside the sandbox to see why.

## Turn it off

Run these two commands:

```sh
oshbx plugins disable github
oshbx setup
```

The next session replaces the sandbox without the provider, and `oshbx rebuild` does at once.
From then on a sandbox can't connect to GitHub.
OpenShell keeps the provider `github` and its token.
Removing the provider in OpenShell drops the token too.

To use another host, a profile without write access, or another binary, turn the plugin off first.
Then copy its directory to `~/.config/oshbx/plugins/github/` and change the copy.
