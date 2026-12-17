# openspec

The OpenSpec store a repository declares, and the OpenSpec configuration of the host.

- **Needs on the host:** `openspec`, which resolves the store a repository declares (`openspec context --json`).
- **Needs in the sandbox:** its layer, which brings the `openspec` command.
- **Declares:** an extra checkout for a repository that declares a store, and the `checkouts`, `push_clean`,
  `push_post` and `push_all_post` hooks.

## The store a repository declares

A repository whose `openspec/config.yaml`
(or `config.yml`)
holds `store: ID` gets the checkout of that store on the host, at the path the host's `openspec context --json` names.
In the sandbox it's `/sandbox/openspec-store-ID`, directly below `/sandbox/`: there it's the mount point of a volume,
which the agent can neither move nor remove.
It's pushed and pulled like the project, with its own state file, `<sandbox>.openspec-<id>.env`.
When several repositories declare one store,
`oshbx pull` run in the directory of that store on the host brings the edits of all the sandboxes that sync it back.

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
The layer keeps the node that runs on the base,
and when neither runs it fails the build and prints the base in the error.
After the build of the image, `openspec --version` runs in it without a network.
The layer sets `OPENSPEC_TELEMETRY=0`, which turns the telemetry of `openspec` off.

The layer installs the package under `/usr/local`,
because the sandbox policy lets the sandbox user read `/usr` and not `/opt`.
