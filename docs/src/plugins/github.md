# github

Use `gh` and `git` on GitHub as you, with the token kept by OpenShell.

- **Needs on the host** a way to give `GH_TOKEN` to `oshbx setup`.
  That can be [pass](pass.md) with the entry `openshell/GH_TOKEN`, or another plugin that gives credentials.
- **Needs in the sandbox** the base `alpine`, whose package `github-cli` the layer installs.
  On another base the build stops and names the base.
- **Declares** the profile `github`, a layer, and the `push_post` hook.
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
