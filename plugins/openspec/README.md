# `openspec` plugin

The plugin syncs the OpenSpec store that a repository declares into the sandbox.
It also copies the OpenSpec configuration of the host in.
Both come from the host.

- **Needs on the host** `openspec`, which resolves the store a repository declares with `openspec context --json`.
- **Needs in the sandbox** its layer, which brings the `openspec` command.
- **Declares** in `plugin.conf` its description,
  and in `plugin.sh` an extra checkout for a repository that declares a store, with the `checkouts`, `push_clean`,
  `push_post`, and `push_all_post` hooks.

A repository chooses which of your stores oshbx syncs, by that `store:` id.
**Open a repository with oshbx when you trust it with that, and not before.**

Turn it on with `oshbx plugins enable openspec`.
The [openspec](https://chadsr.github.io/oshbx/plugins/openspec.html) page of the docs has more.
