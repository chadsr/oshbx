# `openspec` plugin

The plugin syncs the OpenSpec store that a repository declares into the sandbox.
It also copies the OpenSpec configuration of the host in.
Both come from the host.

- **Needs on the host** `openspec`, which resolves the store a repository declares with `openspec context --json`.
- **Needs in the sandbox** its layer, which brings the `openspec` command.
- **Declares** an extra checkout for a repository that declares a store.
  It also declares the `checkouts`, `push_clean`, `push_post`, and `push_all_post` hooks.

## The store a repository declares

A repository whose `openspec/config.yaml` or `config.yml` holds `store: ID` declares a store.
The checkout of that store on the host is at the path that `openspec context --json` prints.
In the sandbox, the store is at `/sandbox/openspec-store-ID`, directly below `/sandbox/`.
It's a plain directory of the sandbox, which the agent can move or remove.
The next pull then reports it as gone, and the next push puts the tree there again.
It's pushed and pulled like the project, with its own state file, `<sandbox>.openspec-<id>.env`.
When repositories share a store, `oshbx pull` in
that store's directory on the host brings back the edits made in the sandboxes that sync it.

A repository with specs of its own doesn't declare a store.
Without a store, you don't get an extra checkout.

**A repository chooses which of your stores oshbx syncs**, by that `store:` id.
The edits of the agent to that store come back into your checkout of it.
**Open a repository with oshbx when you trust it with that, and not before.**

When oshbx can't find a store, it warns and skips the sync.

## The configuration of the host

After each push, `push_clean` removes `/sandbox/.config/openspec`,
and `push_post` puts a copy of the host's openspec configuration there, links followed.
Nothing of what the agent planted there before remains.
A failure is a warning.

When oshbx has pushed every checkout, `push_all_post` registers each store that the sandbox contains.
It runs `openspec store register --id ID --yes`, with the id the repository declares and with confirmation,
because the sandbox has no terminal to answer.

## The layer

`openspec` is the npm package `@fission-ai/openspec`, installed at a pinned version,
run by a Node.js of the official image.
Node.js targets one libc.
The layer keeps the node that runs on the base and fails the build, naming the base, when neither runs.
It sets `OPENSPEC_TELEMETRY=0`, and after the build `openspec --version` runs in the image without a network.
The package goes under `/usr/local`, since the sandbox policy lets the sandbox user read `/usr` but not `/opt`.
