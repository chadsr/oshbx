# Security

The sandbox stands between the agent and your machine.
It protects the machine from an agent that is buggy, or misled by something it reads.

```mermaid
flowchart TB
  subgraph machine["Your machine"]
    repo["Your repository<br/>with its .git"]
    plugins["Plugins<br/>hooks, image layers, network rules"]
    oshbx["oshbx"]
    docker["Docker or Podman<br/>the image"]
    copy["A copy of the agent's state<br/>plain files"]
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
  oshbx -->|"builds the image"| docker
  oshbx <-->|"the rules, the tree, each command"| gw
  oshbx ==>|"the state out at the end of a pull, back into a new sandbox"| state
  oshbx -->|"saves it as plain files"| copy
  gw <==>|"your tree in, its edits out"| tree
  gw ==>|"starts it under the rules<br/>with a placeholder for each key"| agent
  agent ==>|"asks the model"| model
  agent ==>|"the host a plugin allows"| hosts
```

The box of the sandbox is the boundary.
The thick arrows are everything that goes in or out of it.
The label of the gateway stands for one arrow that isn't drawn, in which OpenShell asks Docker to start the sandbox.

## What protects the machine

- **The network starts closed.**
  A plugin opens a host, for one program.
- **The system files are read-only,** and a sandbox that can't apply its file rules doesn't start.
- **Keys stay with OpenShell.**
  The sandbox works with a placeholder for each key.
- **The merge never writes under `.git`** of your repository, nor through a link of yours.

## What it doesn't protect you from

- **The agent doesn't ask before it acts.** Read the diff before you commit.
- **Agents on one repository share a sandbox** and aren't isolated from each other.
  See [Sessions](sessions.md).
- **Plugins run on your machine as you.**
  Turn on the ones you trust and leave the rest off.
- **A plugin gives the agent its host.**
  With `github` on, the agent can act on GitHub as you.
- **The saved state is as untrusted as what the agent prints.** oshbx saves each directory the plugins persist or cache
  as one archive under `~/.local/state/oshbx-sync/`, readable by you alone.
  An archive keeps the links and the file modes of the sandbox, and a tool that extracts it by hand gets both.
  The logins of the agents are in there in plain form, and what the agent reads can leave the sandbox with its state.
  Remove it with `oshbx prune --state` when you no longer need it.

## Report a vulnerability

Open an issue: <https://github.com/chadsr/oshbx/issues/new>.
