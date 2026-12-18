# OpenCode

OpenCode as an agent of oshbx, run with `oshbx opencode`.

- **Registers** the command `opencode`, which a session runs in the sandbox.
- **Persists** `<sandbox>-data` at `/sandbox/.local/share/opencode`,
  `<sandbox>-state` at `/sandbox/.local/state/opencode` and `<sandbox>-plan` at `/sandbox/.opencode/plan`.
  They hold the sessions and the prompt history of OpenCode, along with its plans.
  A replacement sandbox mounts the three volumes again.
- **Copies in** at every push, into `/sandbox/.config/opencode`,
  each of these entries of the host's `${XDG_CONFIG_HOME:-$HOME/.config}/opencode` that exists.
  The entries are `AGENTS.md`, `agents`, `cli.json`, `commands`, `dcp.jsonc`, and `opencode.jsonc`.
  The layer follows links.
- **Removes** what the agent may have planted in their place, before the copy and on every push.
  That's `/sandbox/.config/opencode`, every entry of `/sandbox/.opencode` but `plan`, `/sandbox/opencode.json`,
  `/sandbox/opencode.jsonc`, `/sandbox/AGENTS.md`, `/sandbox/CLAUDE.md`, and `/sandbox/.claude`.

The copy goes in as it is on the host.
Keep keys out of it and declare a variable instead, as the provider plugins do.

Turn it on with `oshbx plugins enable opencode docker pass`, and a provider plugin such as `openai`, then `oshbx setup`.
The provider plugin brings the profile.
The profile gives the name of the key that the agent needs.
The [opencode](https://chadsr.github.io/oshbx/plugins/opencode.html) page of the docs has more.
