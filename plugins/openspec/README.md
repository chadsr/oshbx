# openspec

The OpenSpec store a repository declares, and the OpenSpec configuration of
the host.

- **Needs on the host:** `openspec`, which resolves the store a repository
  declares (`openspec context --json`).
- **Needs in the sandbox:** its layer, which brings the `openspec` command.
- **Declares:** an extra checkout for a repository that declares a store, and
  the `checkouts`, `push_clean`, `push_post` and `push_all_post` hooks.

## The store a repository declares

A repository whose `openspec/config.yaml` (or `config.yml`) holds `store: ID`
gets the checkout of that store on the host, at the path the host's
`openspec context --json` names. In the sandbox it is
`/sandbox/openspec-store-ID`, directly below `/sandbox/`: there it is the
mount point of a volume, which the agent can neither move nor remove. It is
pushed and pulled like the project, with its own state file,
`<sandbox>.openspec-<id>.env`.

A repository with specs of its own declares no store: no extra checkout is
declared for it.

**A repository chooses which of your stores oshbx syncs**, by that `store:`
id, and the edits of the agent to that store come back into your checkout of
it. **Open a repository with oshbx only when you trust it with that.**

Nothing here is fatal: a store that cannot be found is a warning, and it is
not synced.

## The configuration of the host

After each push, `push_clean` removes `/sandbox/.config/openspec`, and
`push_post` puts a copy of the host's openspec configuration there, links
followed. What the agent planted there before is gone. A failure is a
warning.

When every checkout is pushed, `push_all_post` registers each store the
sandbox holds: `openspec store register`.

## The layer

`openspec` is the npm package `@fission-ai/openspec`, installed at a pinned
version, run by a Node.js of the official image. Node.js is built for one
libc, so the layer keeps the node that runs on the base, and fails the build
naming the base when neither does. After the image is built,
`openspec --version` runs in it with no network. The layer sets
`OPENSPEC_TELEMETRY=0`, so `openspec` sends no telemetry.

The package is installed under `/usr/local`, as the sandbox policy lets the
sandbox user read `/usr` and not `/opt`.
