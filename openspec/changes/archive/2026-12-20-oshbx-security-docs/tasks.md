# Tasks

The checks split in two, as the checks of the docs do today.
The `docs` step of `hk.pkl` builds the site,
and from this change on it also checks that the diagram is in what it built.
The jobs of CI that run the tests install `bats`, `jq` and the libraries of bats alone.
A test that builds the site would not find `mdbook` there.

`mdbook-mermaid` comes from crates.io through `cargo:`, and `mise.lock` is tracked.
The tasks that install the tool, bump the lock and build the site need the network.
Each one says so.

## 1. The README, `SECURITY.md` and the page

- [x] 1.1 In `README.md`, add `## What it decides for you` right after `## Features`,
      and `## Security` right before `## Sessions`, with the first two blocks under `The text` below.
      The file has edits of its own in the working tree, and they stay as they are.
      Create `SECURITY.md` at the root with the third block.
      Run `rumdl fmt README.md SECURITY.md`.
      Verify that the three cases of 1.1 on these files pass, and that `vale README.md SECURITY.md` has zero errors.
- [x] 1.2 Create `docs/src/security.md` with the last block under `The text`, diagram included.
      In `docs/src/SUMMARY.md`, add `- [Security](security.md)` right after `- [Configuration](configuration.md)`.
      Run `rumdl fmt docs/src/security.md docs/src/SUMMARY.md`.
      Verify that `vale docs/src/security.md` has zero errors, and that `mdbook build docs` passes.
      The diagram is a code block until the preprocessor of 2.2 arrives.

## 2. The tool and the build of the docs

- [x] 2.1 In `mise.toml`, add `rust = "stable"`,
      `cargo-binstall = "1.30.0"` and `"cargo:mdbook-mermaid" = "0.17.1"` to `[tools]`, each in the order of the list.
      On a machine with the network, run `mise lock rust cargo-binstall cargo:mdbook-mermaid` and `mise install`.
      The lock takes the three tools alone, because `mise lock --bump` would also move `openshell`,
      whose request is `latest`.
      Verify there that `mise exec -- mdbook-mermaid --version` prints `0.17.1`, and that `mise.lock` changed.
- [x] 2.2 In `.gitignore`, add `/docs/mermaid.min.js` and `/docs/mermaid-init.js`,
      under a comment that says `mdbook-mermaid install docs` writes them.
      On the machine of 2.1, run `mise exec -- mdbook-mermaid install docs`.
      Verify that `docs/book.toml` has `[preprocessor.mermaid]` with `command = "mdbook-mermaid"`,
      and the two scripts in `additional-js`.
      Verify that `docs/mermaid.min.js` and `docs/mermaid-init.js` are there,
      and that `git check-ignore docs/mermaid.min.js docs/mermaid-init.js` prints both.
- [x] 2.3 In `hk.pkl`, make the `docs` step run `mdbook-mermaid install docs && mdbook build docs`.
      After that, the step fails unless `docs/book/security.html` has `class="mermaid"`
      and a `docs/book/mermaid-*.min.js` is there. mdBook 0.5.4 copies each script of `additional-js` under a name with
      a hash, such as `mermaid-eefea253.min.js`.
      In `.github/workflows/pages.yml`, change the line
      that builds to `mdbook-mermaid install docs && mdbook build docs`.
      Verify on the machine of 2.1 that `hk check docs` passes.
      Also verify that the last two lines of the command fail once the `docs/book/mermaid-*.min.js` is removed
      and they run alone.
      The step itself would build the script again.

## 3. The whole

- [x] 3.1 Run `hk check --all`, `bats --print-output-on-failure tests`
      and `openspec validate oshbx-security-docs --strict`.
      The first needs the tool of 2.1.
      Verify that each passes.

## The text

The README, right after `## Features`:

```markdown
## What it decides for you

- **A small sandbox.** Alpine, bash and git, one user, and nothing an agent doesn't need.
- **The network starts closed.** A plugin opens a host, for one program.
- **The agent writes in two places,** its copy of your tree and its home directory. The system files are read-only.
- **Keys stay with OpenShell.** The sandbox works with a placeholder for each key.
- **The agent doesn't ask before it acts,** because the sandbox is the guard.
- **Telemetry and auto-updates are off,** and the logins of an agent are kept from one session to the next.
```

The README, right before `## Sessions`:

```markdown
## Security

The sandbox stands between the agent and your machine.
It protects the machine from an agent that is buggy, or misled by something it reads.

It doesn't protect you from what you allow:

- **The agent doesn't ask before it acts.** Read the diff before you commit.
- **Agents on one repository share a sandbox** and aren't isolated from each other.
- **Plugins run on your machine as you.** Turn on only the ones you trust.
- **A plugin gives the agent its host.** With `github` on, the agent can change things on GitHub as you.

The [Security](docs/src/security.md) page of the docs shows the boundaries in one picture.
```

`SECURITY.md`:

```markdown
# Security

Report a vulnerability in an issue: <https://github.com/chadsr/oshbx/issues/new>.

See [Security](docs/src/security.md) for what the sandbox protects, and what it doesn't.
```

`docs/src/security.md`:

````markdown
# Security

The sandbox stands between the agent and your machine.
It protects the machine from an agent that is buggy, or misled by something it reads.

```mermaid
flowchart TB
  subgraph machine["Your machine"]
    repo["Your repository<br/>with its .git"]
    plugins["Plugins<br/>hooks, image layers, network rules"]
    oshbx["oshbx"]
    docker["Docker or Podman<br/>the image and the volumes"]
    gw["OpenShell gateway<br/>your keys"]
  end
  subgraph sb["Sandbox: the boundary"]
    state["The agent's logins and sessions"]
    tree["A copy of your tree"]
    agent["The agent<br/>Claude Code, Codex or OpenCode"]
  end
  subgraph outside["Outside your machine"]
    model["The model<br/>such as api.anthropic.com"]
    hosts["What a plugin opens<br/>such as GitHub"]
  end

  repo <-->|"your tree in, its edits back as a merge"| oshbx
  plugins -->|"hooks"| oshbx
  oshbx -->|"builds the image, makes the volumes"| docker
  oshbx <-->|"the rules, the tree, each command"| gw
  docker -->|"mounts them"| state
  docker -->|"mounts it"| tree
  gw <==>|"your tree in, its edits out"| tree
  gw ==>|"starts it under the rules<br/>with a placeholder for each key"| agent
  agent ==>|"asks the model"| model
  agent ==>|"the host a plugin allows"| hosts
```

The box of the sandbox is the boundary. The thick arrows are everything that goes in or out of it.
The label of the gateway stands for one arrow that isn't drawn, in which OpenShell asks Docker to start the sandbox.

## What protects the machine

- **The network starts closed.** A plugin opens a host, for one program.
- **The system files are read-only,** and a sandbox that can't apply its file rules doesn't start.
- **Keys stay with OpenShell.** The sandbox works with a placeholder for each key.
- **The merge never writes under `.git`** of your repository, nor through a link of yours.

## What it doesn't protect you from

- **The agent doesn't ask before it acts.** Read the diff before you commit.
- **Agents on one repository share a sandbox** and aren't isolated from each other. See [Sessions](sessions.md).
- **Plugins run on your machine as you.** Turn on only the ones you trust.
- **A plugin gives the agent its host.** With `github` on, the agent can change things on GitHub as you.

## Report a vulnerability

Open an issue: <https://github.com/chadsr/oshbx/issues/new>.
````

## Workflow follow-up

- Look at the page in a browser, with `mdbook serve docs`, in a light theme and a dark one.
  The diagram is drawn, and its arrows don't cross.
  Where Mermaid lays it out otherwise, the fix is in the order of the lines of the diagram.
- After the merge to main, the Pages workflow publishes the site.
  Open the page there and check that the diagram is drawn.
- Archive the change once the tasks are complete.
