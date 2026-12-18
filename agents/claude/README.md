# Claude

Claude Code as an agent of oshbx, run with `oshbx claude`.

- **Registers** the command `claude`, which a session runs in the sandbox.
- **Persists** `<sandbox>-claude` at `/sandbox/.local/share/claude`.
  It holds the sessions and the history of Claude Code, which a replacement sandbox keeps.
  The layer points `CLAUDE_CONFIG_DIR` there.
- **Copies in** at every push, into that same directory,
  each of these entries of the host's `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` that exists.
  The entries are `CLAUDE.md`, `rules`, `settings.json`, `agents`, `commands`, `skills`, and `hooks`.
  The layer follows links.
- **Removes** what the agent may have planted in their place, before the copy and on every push.
  That's those entries and `plugins` in that directory, plus `.claude`, `.claude.json`,
  and `CLAUDE.md` in the home directory.

The copy goes in unchanged from the host, and `settings.json` can hold keys in its `env` block.
Keep keys out of it.

Turn it on with `oshbx plugins enable claude docker pass anthropic`, then `oshbx setup`.
The `anthropic` plugin brings the profile.
The key is `openshell/ANTHROPIC_API_KEY` in `pass`,
or an entry of account `ANTHROPIC_API_KEY` in the keychain or in the Secret Service.
Claude Code sends the key in the `x-api-key` header.
The [claude](https://chadsr.github.io/oshbx/plugins/claude.html) page of the docs has more.
