# Design

## Context

See `proposal.md` for the motivation.
The change builds on:

- **The profile of a plugin.**
  `oshbx-provider-plugins` is archived.
  The `profile.yaml` of a plugin that is on is one of the profiles: `oshbx setup` lints and imports it,
  asks each variable of its `env_vars` of the `secret` hooks and creates the provider.
  The setup stops when two profiles share one `id`.
  A sandbox is created with `--provider` for each profile, and the marker hashes the policy and the profile files,
  so a sandbox is replaced when they change.
  This change adds nothing to the core for the profile.
- **OpenShell.**
  A provider of a profile contributes its policy to a sandbox.
  The credential resolves only at the endpoints of the profile, which need L7 inspection.
  An `Authorization` binding accepts `Bearer`, `token` and `Basic`:
  for Basic the client sends a placeholder as the password, and the gateway puts the token in its place.
  `binaries` are paths.
  An endpoint without `path` matches every path.
  The documentation of OpenShell shows a GitHub profile, read-only: `category: source_control`, `auth_style: bearer`,
  `header_name: authorization`, and rules on `github.com` that allow GET, HEAD and OPTIONS,
  which covers a clone and a fetch, and block a push.
- **What `gh` and git send.**
  `gh api` sends `Authorization: token <token>` (`api/http_client.go` of `cli/cli`).
  With `GH_TOKEN` set, `gh` is logged in, and `gh auth git-credential` gives git that token: git sends Basic over HTTPS.
  `gh auth setup-git` writes that helper into the global configuration of git, for `https://github.com` alone.
- **The hosts.**
  `plugins/mise/network.yaml` lists `github.com` and `api.github.com` for `mise`,
  with `allow_encoded_slash: true` on `api.github.com`,
  and says that every policy that references the host must agree on it.
- **The checkout in the sandbox.**
  `prepare` in `lib/oshbx/sandbox.sh` makes it with `git init` and a fetch of a bundle: it has no remote.
  The push in `lib/oshbx/sync.sh` sets the git identity after the hooks, with `sx -- git -C "$TARGET" config`.
- **The image.**
  The base `bases/alpine` is Alpine 3.25, which has the package `github-cli`.
  The layer of `agents/opencode` stops a build on a base that has no binary for it, and prints the base in its message.

The requirements are in `specs/`, which this document doesn't restate.

## Goals / Non-Goals

**Goals:**

- An agent works on GitHub as the user, with `gh` and with plain `git`: push, pull request, issue.
- The token never enters a sandbox.
- With the plugin off, a sandbox has no provider of GitHub, so an agent in it can't act on GitHub as the user.
- Each checkout in the sandbox has the `origin` of its repository on the host.

**Non-Goals:**

- Hosts beyond `api.github.com` and `github.com`: `uploads.github.com`, raw files and releases.
- GitHub Enterprise, and a base that isn't Alpine.
  A user brings a plugin of their own.
- A read-only variant, and rules that narrow the mutations of GraphQL.
  A user changes the profile.
- A second variable, `GITHUB_TOKEN`.
- An upstream for a bare `git push`, and instructions for agents about acting on GitHub.
- The mechanism that makes the `profile.yaml` of a plugin a profile: `oshbx-provider-plugins` brought it.

## Decisions

1. **The plugin has no `network.yaml`.**
   The provider contributes the two hosts, for `gh` and `git` alone.
   *Alternative:* a fragment in the form of that of `plugins/mise`, with rules for every process of the sandbox.
   It's a second description of the same hosts to keep in agreement, and it gives every process the route.

2. **The hosts, the access and the binaries.**
   `api.github.com` serves the REST API and GraphQL, and `github.com` serves the git transport over HTTPS.
   `gh` reads and writes pull requests and issues through GraphQL,
   so one endpoint without `path` and without rules covers both.
   The user asked for commits, pull requests and issues, so the access is read-write.
   `api.github.com` has `allow_encoded_slash: true`, to agree with `plugins/mise`.
   *Alternative:* the read-only profile of the documentation of OpenShell.
   Its rules on `github.com` let the agent clone and fetch, but not push.

3. **Git takes its token from `gh`.**
   `github_push_post` runs `gh auth setup-git` after each push, with `sx --`.
   It writes the home of the sandbox user, which a new sandbox doesn't keep.
   *Alternative:* the token in the URL of `origin`: the token would be in a file of the sandbox.
   *Alternative:* a credential helper of our own: the one of `gh` is one command and does the same.

4. **The SSH spellings of GitHub become HTTPS.**
   `url.https://github.com/.insteadOf` goes into the global configuration of git twice,
   for `git@github.com:` and for `ssh://git@github.com/`.
   The sandbox has no key and the profile has no port 22.
   *Alternative:* an endpoint for `ssh.github.com`: it needs a key in the sandbox.

5. **A failure of the hook warns, and the push goes on.** As `mise_push_post` does.
   The agent still has the API through `gh`, and the message says what to run.

6. **`gh` comes from the package of Alpine.**
   One line in the layer, `apk add --no-cache github-cli`, as the base installs its packages without pins.
   The package puts `gh` at `/usr/bin/gh`.
   Where the base has no `apk`, the build stops and prints the base, as the layer of `opencode` does.
   `GH_NO_UPDATE_NOTIFIER=1` stops `gh` from looking for a new release.
   As `Pinned variables` in the `sandbox-image` spec asks of a variable a layer sets with `ENV`,
   `image/profile.sh` marks it readonly and goes to `/etc/profile.d/github.sh`, as in the layer of `openspec`.
   *Alternative:* the tarball of a release, pinned by checksum:
   a version and a digest for each architecture to keep current.
   *Alternative:* an image by digest: none is known to have `gh` in it.

7. **`origin` goes in through `git remote`, where the identity goes.**
   In the push of `lib/oshbx/sync.sh`, after the identity, the URL of the host is `git remote get-url origin`,
   and `sed -E 's#^(https?://)[^/]*@#\1#'` removes a user and a password from it. oshbx removes `origin` of the checkout
   and adds it when the host has one.
   The removal comes first, so a URL or a push URL that an agent set is gone.
   *Alternative:* an argument of `oshbx prepare`: it changes a function that `tests/image.sh` calls.

8. **The tests use the mocks of the tree**, in the form of those of `mise` and `pass`.
   A `gh` that does nothing replaces `gh` on the PATH of a test, and a test without it has the hook fail.

## Risks / Trade-offs

- [The profile wasn't linted in planning:
  `openshell profile lint` was blocked in the sandbox of planning] → Task 1.1 lints and imports it on a gateway
  before anything else is built, and changes what the lint rejects.
- [`/usr/bin/gh` is where the package of Alpine puts `gh`, as far as known:
  the page of the package couldn't be loaded] → `oshbx_runs gh` runs `gh --version` in the final image,
  and the check fails with the image in its message.
  The follow-up checks the path in the image.
- [The documentation doesn't cover a push over the git transport of GitHub through a gateway:
  the example of OpenShell covers a clone and a fetch] → The follow-up pushes a branch from a sandbox.
  The profile of the plugin is the one place to change should it fail.
- [`gh` sends `token` and git sends `Basic`] → An `Authorization` binding accepts both.
- [A sandbox with the plugin can act on GitHub as the user,
  and the content of a repository can make an agent act] → The plugin is off until a user turns it on.
  The README says to use a fine-grained token with access to the repositories the user picks.
  An agent acts on GitHub as the user there, as on a host.
- [`oshbx-provider-plugins` brings no helper that makes a sandbox ready for the profile of a plugin,
  and its tests loop over a table of the provider plugins by name] → `github_on` does it for this plugin alone,
  and the tests of `github` are separate from the loop, since its profile has two hosts and two binaries.
- [It edits the table and the snippet of `README.md`, and the Purpose of `bundled-plugins`,
  as this change does] → This change edits them as they are after it.
- [Turning the plugin off leaves the provider `github` and its token in OpenShell] → No sandbox gets the provider
  once the plugin is off.
  The README says so, and says to remove the provider in OpenShell to drop the token too.
- [A sandbox that runs keeps its provider of GitHub until it's replaced] → After the plugin is turned off,
  `oshbx setup` and the next session replace it, and `oshbx rebuild` does at once.
  The README of the plugin says so.
- [With the plugin on, `gh` and `git` alone reach GitHub] → The profile lists `gh` and `git` as its binaries.
  A user who needs another adds its path to a copy of the plugin.
