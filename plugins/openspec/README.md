# openspec

The OpenSpec store a repository declares, and the OpenSpec configuration of the host.

- **Needs on the host:** `openspec`, which resolves the store a repository declares (`openspec context --json`).
- **Needs in the sandbox:** its layer, which brings the `openspec` command.
- **Declares:** an extra checkout for a repository that declares a store, and the `checkouts`, `push_clean`,
  `push_post` and `push_all_post` hooks.

## The store a repository declares

A repository whose `openspec/config.yaml` or `config.yml` holds `store: ID` gets that store's checkout on the host,
at the path `openspec context --json` names.
In the sandbox it's `/sandbox/openspec-store-ID`, directly below `/sandbox/`:
the mount point of a volume the agent can neither move nor remove.
It's pushed and pulled like the project, with its own state file, `<sandbox>.openspec-<id>.env`.
When several repositories declare one store,
`oshbx pull` in that store's directory on the host brings back the edits of all the sandboxes that sync it.

A repository with specs of its own does not declare a store, and without a store there is no extra checkout.

**A repository chooses which of your stores oshbx syncs**, by that `store:` id,
and the edits of the agent to that store come back into your checkout of it.
**Open a repository with oshbx when you trust it with that, and not before.**

Nothing here is fatal.
When oshbx can't find a store, it warns and skips the sync.

## The configuration of the host

After each push, `push_clean` removes `/sandbox/.config/openspec`,
and `push_post` puts a copy of the host's openspec configuration there, links followed.
Nothing of what the agent planted there before remains.
A failure is a warning.

When oshbx has pushed every checkout, `push_all_post` registers each store that the sandbox contains:
`openspec store register` with the id the repository declares (`--id`) and with confirmation (`--yes`),
because the sandbox has no terminal to answer.

## The layer

`openspec` is the npm package `@fission-ai/openspec`, installed at a pinned version,
run by a Node.js of the official image.
Node.js targets one libc.
The layer keeps the node that runs on the base and fails the build, naming the base, when neither runs.
It sets `OPENSPEC_TELEMETRY=0`, and after the build `openspec --version` runs in the image without a network.
The package goes under `/usr/local`: the sandbox policy lets the sandbox user read `/usr`, not `/opt`.
