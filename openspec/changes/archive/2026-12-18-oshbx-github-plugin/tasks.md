# Tasks

The plugin follows `plugins/mise`: a layer, a `plugin.sh` with a hook and a README.
`oshbx-provider-plugins` is archived: the `profile.yaml` of a plugin that is on is one of the profiles.
This change applies after it.
Its tests go over the provider plugins by name, and `github` isn't in their table.
The tests of the plugin go in `tests/bundled-plugins.bats`, next to those of `pass`,
and those of `origin` in `tests/push.bats`.

## 1. The `github` plugin

- [x] 1.1 In `plugins/github/profile.yaml`,
      write the profile of the requirement "The profile of GitHub comes with the plugin" (decision 2).
      `id` is `github`, `display_name` is `GitHub` and `category` is `source_control`.
      The credential `token` has `env_vars: [GH_TOKEN]`, `required: true`, `auth_style: bearer`,
      `header_name: authorization` and `stable_placeholder: true`.
      Each endpoint, `api.github.com` and `github.com`, has `port: 443`, `protocol: rest`,
      `access: read-write` and `enforcement: enforce`, and `api.github.com` has `allow_encoded_slash: true` too.
      `binaries` is `[/usr/bin/gh, /usr/bin/git]`.
      The planning couldn't lint the profile.
      Before the rest is built, run `openshell profile lint -f plugins/github/profile.yaml` on a gateway.
      Change in this file what the lint rejects.
      Verify that the lint passes.
- [x] 1.2 In `plugins/github/image/Dockerfile`, write the layer on the model of `agents/opencode/image/Dockerfile`
      (decision 6).
      It has the line of the syntax, `ARG BASE`, `FROM ${BASE}` and `USER root`.
      It has `# hadolint ignore=DL3018` and `RUN if command -v apk >/dev/null; then apk add --no-cache github-cli; fi`,
      `ENV GH_NO_UPDATE_NOTIFIER=1`, `COPY profile.sh /etc/profile.d/github.sh`,
      a `RUN` that stops with the base in its message when `gh --version` doesn't run, and `USER 1000`.
      `image/profile.sh` is on the model of `plugins/openspec/image/profile.sh`, which `Pinned variables` asks for.
      The message is
      `ERROR: the github plugin has no gh for this base: <ID VERSION_ID>; build on alpine (base=alpine in config)`.
      Verify that `hk check plugins/github/image/Dockerfile` passes.
- [x] 1.3 In `plugins/github/plugin.sh`, add `github_push_post` (decisions 3, 4 and 5).
      It runs `gh auth setup-git` in the sandbox with `sx --`,
      then `git config --global --replace-all url.https://github.com/.insteadOf git@github.com:`
      and `git config --global --add url.https://github.com/.insteadOf ssh://git@github.com/` the same way.
      `git config` sets one value a call.
      The second line needs `--add`, and a later push leaves two lines, not more.
      Where one of them fails, it prints
      `WARNING: could not set git up for GitHub; run 'gh auth setup-git' in the sandbox` to stderr and returns 0.
      Add `github_image_built() { oshbx_runs gh; }`.
      Verify that `hk check plugins/github/plugin.sh` passes.
- [x] 1.4 In `tests/bundled-plugins.bats`, add `github_on`.
      It links the plugin as `use_bundled plugin github` does and makes a sandbox ready for its profile:
      `profiles.sha256` covers `plugins/github/profile.yaml` too, and the mock sandbox has `provider-github`.
      Give `pass_entry` the name of the entry as its second argument, `ZAI_CODING_PLAN_API_KEY` by default.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 1.5 In `tests/bundled-plugins.bats`,
      add a test per scenario of the requirements "The GitHub layer" and "Git takes its token from `gh`."
      The tests take the form of those of `mise`.
      "A base without apk" needs a build: it's a check of the follow-up.
      "The check" uses `ready proj`, `github_on` and `agent_binary a 'true'`.
      The session succeeds, and `gh --version` ran in the final image with no network after its build.
      `image/profile.sh` marks the `GH_NO_UPDATE_NOTIFIER=1` of the layer readonly.
      "A push" uses `ready proj a`, `github_on` and `agent_binary gh true`.
      The push succeeds, and the log has `gh auth setup-git`
      and `git config --global` with each of the two `insteadOf` lines.
      "It fails" is the same without `gh` on PATH: the push succeeds with the warning,
      and the log has no `git config --global`.
      "The plugin is off" is `ready proj a` alone: the log has neither `gh auth` nor `git config --global`.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 1.6 In `tests/bundled-plugins.bats`,
      add a test per scenario of the requirement "The profile of GitHub comes with the plugin."
      The tests take the form of those of `pass`.
      "The plugin is on" uses `pass_profile`, then links `github` and gives `pass` the entry `GH_TOKEN`,
      with `MOCK_PROFILES=import` and `MOCK_PASS_TOKEN=t0k3n`.
      The setup succeeds with `==> profile import: github` and `==> provider create: github`.
      The log has `pass show openshell/GH_TOKEN`, and the environment of the provider call has `GH_TOKEN=t0k3n`.
      "The plugin is off" is the test of `pass` for an entry, without `github`: the log has no `github`.
      "The plugin turned off after a setup" uses `ready proj a`, `github_on` and `agent_binary a 'true'`.
      The session passes `--provider github` to `sandbox create`.
      With the plugin gone, the session fails and says to run `oshbx setup`.
      The setup that follows asks OpenShell nothing about `github`,
      and the session after that creates a sandbox without `--provider github`.
      "The profile matches the binaries" and "Nothing else" read `plugins/github`, which has `image/profile.sh` too.
      Verify that `bats --print-output-on-failure tests/bundled-plugins.bats` passes.
- [x] 1.7 In `plugins/github/README.md`, write the README on the model of `plugins/keychain-macos/README.md`.
      Say in one sentence what the plugin gives: `gh` and `git` on GitHub as the user, with the token kept by OpenShell.
      **Needs on the host:** a way to give `GH_TOKEN` to `oshbx setup`:
      `plugins/pass` with the entry `openshell/GH_TOKEN`, or another plugin that gives credentials.
      **Needs in the sandbox:** the base `alpine`, whose package `github-cli` the layer installs.
      On another base the build stops and says which base it is.
      **Declares:** the profile `github`, a layer and the `push_post` hook.
      It doesn't declare a network rule.
      Add a section "The profile" and say in it that `GH_TOKEN` is `auth_style: bearer` for the `authorization` header.
      Say that the access is read-write at `api.github.com` and `github.com`,
      and that the binaries are `/usr/bin/gh` and `/usr/bin/git`.
      Say that the value goes to OpenShell, which keeps it and hands the agent a placeholder: it never enters a sandbox.
      Say that other processes can't connect to either host, and that `uploads.github.com`,
      raw files and releases aren't in the profile.
      Add a section "Set a credential" with `pass insert openshell/GH_TOKEN`.
      Say to use a fine-grained token and to limit it to the repositories the user picks.
      An agent acts on GitHub as the user there, and the content of a repository can make it act, as on a host.
      Add a section "Git" and say in it that git takes its credential from `gh` after each push.
      Say that `git@github.com:` and `ssh://git@github.com/` read as `https://github.com/`,
      and that `origin` is the repository as on the host, from which `gh` reads it.
      Add a section "Turn it off" with `oshbx plugins disable github` and `oshbx setup`.
      Say that the next session replaces the sandbox without the provider, and that `oshbx rebuild` does at once.
      Say that a sandbox can't connect to GitHub once the plugin is off.
      Say that OpenShell keeps the provider `github` and its token,
      and that removing the provider in OpenShell drops the token too.
      Say that a user who needs another host,
      a read-only profile or another binary copies the plugin directory to `~/.config/oshbx/plugins/github/`.
      That user then changes the copy.
      Verify that `hk check plugins/github/README.md` passes.
- [x] 1.8 In `README.md`, add a row for `github` to the table of the bundled plugins,
      after the plugins that give credentials.
      The row says `gh` and `git` on GitHub as the user, with the token kept by OpenShell.
      Change of the apply: the snippet of setup stays a plain example, with no comment of its own.
      The table has a column `Secret` with the variable a plugin requires, `GH_TOKEN` here, and nothing where none is.
      Verify that `hk check README.md` passes.
- [x] 1.9 In `openspec/specs/bundled-plugins/spec.md`, make the Purpose end its list with `the access to GitHub`,
      after what `oshbx-provider-plugins` put there.
      Verify that `hk check openspec/specs/bundled-plugins/spec.md` passes.

## 2. The origin in each checkout

- [x] 2.1 In `lib/oshbx/sync.sh`, after the lines that set the git identity, set `origin` of the checkout (decision 7).
      Take its URL on the host with `git remote get-url origin`,
      and remove a user and a password with `sed -E 's#^(https?://)[^/]*@#\1#'`.
      Remove `origin` of the checkout whether or not the host has one, and add it when the host has one.
      A host without `origin` isn't an error.
      Verify that `hk check lib/oshbx/sync.sh` passes.
- [x] 2.2 In `tests/push.bats`, add a test per scenario of the requirement "The origin goes along."
      It takes the form of the test of the git identity.
      "The host has an origin" gives the project an `origin`.
      It then adds another `origin` and a push URL to the checkout in the sandbox.
      After the push, `git -C "$(sb "$d")" remote get-url origin`
      and `remote get-url --push origin` give the URL of the host.
      "The host has none" adds an `origin` to the checkout in the sandbox.
      After the push, `git -C "$(sb "$d")" remote` doesn't print a remote.
      "A password in the URL" gives the project the URL `https://one:t0k3n@github.com/one/two.git`.
      After the push, the checkout has `https://github.com/one/two.git`.
      `t0k3n` isn't in any file of the `.git` of the checkout.
      Verify that `bats --print-output-on-failure tests/push.bats` passes.
- [x] 2.3 In `docs/reference.md`, after the sentence on the git identity in the section on push, add a sentence.
      It says that `origin` of the checkout is the repository as on the host,
      without the user and the password of its URL.
      Verify that `hk check docs/reference.md` passes.

## 3. Checks

- [x] 3.1 Verify that `bats --print-output-on-failure tests` passes and that `hk check --all` passes.

## Workflow follow-up

- With the plugin and `plugins/pass` on, and a fine-grained token in `pass`, run `oshbx setup` on a gateway.
  Check that the profile is linted and imported,
  and that `openshell provider get github` doesn't show the value of the token.
- Build the image and check that `command -v gh` in it gives `/usr/bin/gh`.
- Build on a base without `apk` and read the message of the layer that says which base it is.
- In a session, run `gh api zen`, `gh pr list` and `gh repo view`.
  Run `git ls-remote origin`, commit and `git push`, and clone a repository written as `git@github.com:OWNER/REPO`.
- With `plugins/mise` and the plugin both on, check that the policy of the sandbox passes the lint of OpenShell.
- Turn the plugin off, run `oshbx setup` and a session.
  Check that the sandbox is replaced and that `openshell sandbox provider list` doesn't list `github`.
  Check that OpenShell still has the provider `github`.
  Find the command of OpenShell that removes a provider.
  Write it into the section "Turn it off" of the README, in place of the sentence about removing the provider.
- Archive the change once the tasks are complete.
