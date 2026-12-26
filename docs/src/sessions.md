# Sessions

A session runs one agent in the sandbox of a repository.

## Start a session

```sh
cd my-project
oshbx           # the default harness
oshbx claude    # a harness that you name
```

Each repository has one sandbox. oshbx works on the top level of the repository, and starts the harness in `dir`,
which defaults to the current directory.
The session ends when the agent exits, with the exit status of the agent.

## The steps of a session

1. oshbx runs the `session_pre` hooks of the harness and of the other plugins.

2. It brings the sandbox up to date, when no other session uses it.
   It builds the image when a layer changed.
   It pulls the work still in the sandbox, then creates, starts, or replaces the sandbox.

3. It pushes the working tree, when this session comes first on the sandbox.

4. The agent runs, in the directory given on the command line.

5. oshbx pulls, whatever exit status the agent returns.

## Start a second session

To start another session, run `oshbx` again from another terminal of the repository,
with the same harness or another one.
The session joins the sandbox that runs.
It pulls the work of the running sessions first, and it doesn't upload anything.
Then it starts its harness in the same sandbox, on the same tree.

A session that joins never rebuilds nor replaces anything.
It stops when the image needs a rebuild or the sandbox a replacement, and when its pull fails.
The session that was already running keeps the sandbox.

The sandbox stops when the last session on it ends.

While a session runs, an edit that you make on the host stays out of the sandbox until a session that pushes starts.
The work of the agent comes back with `oshbx pull` before the session ends, and at the end of the session.

> [!CAUTION]
> Agents on the same repository share one sandbox, image, network policy, and `HOME`.
> They're **not isolated** from each other.
> One can run or reconfigure the tools of another,
> or steer it through files in the tree such as `CLAUDE.md` and `AGENTS.md`.
> Don't enable two or more agents on a repository unless you trust them together.

## Commands refused during a session

oshbx refuses these commands while a session runs, because each would overwrite or delete what the agent works on:

- `oshbx push`
- `oshbx stop`
- `oshbx rebuild`
- `oshbx discard`

`oshbx pull` runs alongside a session, and it leaves the sandbox to it.
