# Sessions

A session runs an agent in the sandbox of a repository:

```sh
cd my-project
oshbx           # the default agent
oshbx claude    # an agent named
```

`dir` stands for a directory of a project, and defaults to the current directory.
One sandbox belongs to each repository.
The command acts on the top level of the repository that contains `dir`.
A session starts the agent in `dir` itself, and ends with the exit status of the agent.

## The steps of a session

1. `oshbx` runs the `session_pre` hooks of the agent and of the plugins.

2. It brings the sandbox up to date when no other session uses it.
   It builds the image when a layer changed.
   It pulls the work still in the sandbox, then creates, starts, or replaces the sandbox.

3. It pushes the working tree, when the session comes first on the sandbox.

4. The agent runs, in the directory given on the command line.

5. `oshbx` pulls, whatever exit status the agent returns.

More sessions, of the same agent or another, join the running sandbox.
The sandbox stops when the last session on it ends.

## Sessions side by side

Start a second session while the first runs, from another terminal of the repository: it joins.
A session that joins pulls the work of the running sessions first.
It doesn't upload, and it starts its agent in the same sandbox, on the same tree.

A session that joins never rebuilds nor replaces anything.
It stops when the image needs a rebuild or the sandbox needs a replacement.
It stops too when its pull fails.
In both cases the session that runs keeps the sandbox.

Each sync comes from a command.
An edit made on the host during a session comes to the sandbox when a session starts that pushes.
The work of the agent comes back with `oshbx pull` meanwhile, and with the pull at the end of the session.

## The cost of sharing

The agents on a sandbox share one image, one policy, and one `HOME`.
They lack isolation from each other.
One can run the binary of another or change its configuration.
It can also steer the others through the files in the tree.
Such files are `CLAUDE.md` or `AGENTS.md`.
Put two agents on one tree when you trust each with that.

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other.
> One agent can influence another through shared files such as `AGENTS.md`.
> Don't enable two or more agents on a repository unless you trust them together.

## Commands refused during a session

oshbx refuses `oshbx push`, `oshbx stop`, `oshbx rebuild`, and `oshbx discard` while a session runs.
Each would overwrite or delete what the agent works on.
`oshbx pull` runs alongside a session, and leaves the sandbox to it.
