# Sessions

A session runs an agent in the sandbox of a repository:

```sh
cd my-project
oshbx           # the default harness
oshbx claude    # a harness named
```

`dir` is a directory of a project and defaults to the current one.
Each repository has one sandbox, and the command works on its top level and starts the harness in `dir`.
A session ends with the exit status of the harness.

## The steps of a session

1. `oshbx` runs the `session_pre` hooks of the harness and of the other plugins.

2. It brings the sandbox up to date when no other session uses it.
   It builds the image when a layer changed.
   It pulls the work still in the sandbox, then creates, starts, or replaces the sandbox.

3. It pushes the working tree, when the session comes first on the sandbox.

4. The agent runs, in the directory given on the command line.

5. `oshbx` pulls, whatever exit status the agent returns.

More sessions, of the same harness or another, join the running sandbox.
The sandbox stops when the last session on it ends.

## Sessions side by side

Start a second session while the first runs, from another terminal of the repository: it joins.
A session that joins pulls the work of the running sessions first, doesn't upload,
and starts its harness in the same sandbox, on the same tree.
It never rebuilds nor replaces anything.
It stops when the image needs a rebuild or the sandbox a replacement, and when its pull fails.
The session that runs keeps the sandbox.

An edit made on the host during a session comes to the sandbox when a session starts that pushes.
The work of the agent comes back with `oshbx pull` meanwhile, and at the end of the session.

## The cost of sharing

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other: one can run or reconfigure the tools of another,
> or steer it through files in the tree such as `CLAUDE.md` and `AGENTS.md`.
> Don't enable two or more agents on a repository unless you trust them together.

## Commands refused during a session

oshbx refuses `oshbx push`, `oshbx stop`, `oshbx rebuild`, and `oshbx discard` while a session runs.
Each would overwrite or delete what the agent works on.
`oshbx pull` runs alongside a session, and leaves the sandbox to it.
