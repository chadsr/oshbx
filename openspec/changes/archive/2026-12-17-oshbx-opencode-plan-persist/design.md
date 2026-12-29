# Design

## Context

See proposal.md for why.
The facts behind the approach:

- `push_clean` runs at every push, before any `push_post`.
- `opencode_push_clean` skips `/sandbox/.opencode` when the user of the sandbox can't write in it.
- A persisted volume is a mount point in the sandbox, and oshbx gives a new one to the user of the image.
- The sandbox side runs busybox ash, and CI runs the tests with the busybox applets first on PATH.

## Goals / non-goals

**Goals:**

- A plan is still there after the next push and after a replacement of the sandbox.
- What the agent plants under `/sandbox/.opencode` still goes before the agent starts again.

**Non-goals:**

- Persisting anything else under `/sandbox/.opencode`.
- Moving the plans to a directory that persists already.

## Decisions

### 1. The volume mounts at `/sandbox/.opencode/plan`, not at `/sandbox/.opencode`

`oshbx_persist /sandbox/.opencode/plan plan` adds one line to the plugin and nothing to the core.
The volume is part of the layout marker, and `oshbx prune` treats it as `-data` and `-state`.

The other ways are listed below.

- Persist `/sandbox/.opencode` whole.
  Then what the agent plants there, a `plugin.json` for one, is still there in the next session,
  which is what the removal exists to prevent.
- Point OpenCode at a directory under `/sandbox/.local/share/opencode`.
  That volume holds the sessions of OpenCode, and it needs OpenCode to take its plans from elsewhere.

### 2. `push_clean` removes every entry of `/sandbox/.opencode` but `plan`

```sh
[ ! -w /sandbox/.opencode ] || find /sandbox/.opencode -mindepth 1 -maxdepth 1 ! -name plan \
  -exec rm -rf -- {} +
```

- The old command, `rm -rf -- /sandbox/.opencode`,
  removes the content of a mounted directory before it fails on the mount point.
  With `plan` mounted, it would empty the volume of the plans at every push.
- `-maxdepth 1` keeps `find` out of `plan`, where `! -name plan` matches every file.
- The guard on `-w` stays, for a `.opencode` that the user of the sandbox can't write in.
- An empty `.opencode` remains when nothing else is in it.
  OpenCode doesn't read it.
- Busybox 1.38.0 ran this line and removed everything next to `plan`,
  and a file and a subdirectory of `plan` were still there.

The other way is listed below.

- Remove `.opencode` too when it's empty, with `rmdir`.
  It keeps one test assertion as it is and adds a command that fails on the mount of `plan`.

## Risks / trade-offs

- [The runtime creates `/sandbox/.opencode` as the parent of a mount point,
  owned by root] → The agent then can't write next to `plan`.
  The guard skips the removal.
  A start in a real sandbox shows whether the agent can write in `plan` itself.

## Migration plan

The first start after the change replaces the sandbox, as after any change to its volumes.
The first push removes the plans from before the change, as each push removed them before.
Rolling back is a revert. oshbx replaces the sandbox again, and the `-plan` volume remains, as `-data` and `-state` do,
until `oshbx prune --volumes` removes it with the volumes of a sandbox it deletes.
