# Proposal

## Why

An agent in a sandbox can read a repository, but it can't act on GitHub: the sandbox has no `gh` and no token for it.
A user who wants the agent to open a pull request, push a branch or close an issue does it by hand after the session.
OpenShell gives the hosts of a profile a token for named binaries,
and keeps it out of the sandbox. oshbx needs a plugin that turns that on, and off again.

## What Changes

- **`plugins/github` brings `gh` and the access to GitHub.**
  A layer installs the `github-cli` package of Alpine.
  A `profile.yaml` gives `gh` and `git` the token in the `Authorization` header, at `api.github.com` and `github.com`,
  read-write.
  A `push_post` hook makes git take its credential from `gh`, and read the SSH spellings of GitHub as HTTPS.
- **With the plugin off, a sandbox has no way to GitHub.** The profile belongs to the plugin.
  `oshbx setup` imports it only while the plugin is on, and a sandbox gets the provider only then.
  Turned off after a setup, the next session says to run `oshbx setup`,
  and the sandbox that oshbx makes after that doesn't get the provider.
- **The checkout in the sandbox gets the `origin` of the host.**
  After each push, `origin` in the checkout is the URL of the host without a user and a password,
  and it isn't there when the host has none.
  `gh` reads the repository from it, with or without the plugin.

Nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bundled-plugins`: the `github` plugin: its layer, its profile and its hook.
- `push`: the `origin` of the host goes into each checkout in the sandbox.

## Impact

- **Code:** `plugins/github/` is new: `image/Dockerfile`, `profile.yaml`, `plugin.sh` and `README.md`.
  `lib/oshbx/sync.sh` sets `origin` after the git identity.
  No command, completion or dependency is added.
- **Image:** the package `github-cli` of Alpine and what it needs go into the sandbox image,
  from the repositories of Alpine.
- **Tests:** `tests/bundled-plugins.bats` and `tests/push.bats`.
- **Docs:** `plugins/github/README.md`, `README.md` and `docs/reference.md`.
- **OpenShell:** a sandbox with the plugin on gets a provider `github`.
  `oshbx setup` passes the token as `--credential GH_TOKEN` through the environment, as for any profile,
  and the sandbox gets a placeholder.
- **Order:** `oshbx-provider-plugins` is archived.
  It made the `profile.yaml` of a plugin a profile, and this change applies after it.
