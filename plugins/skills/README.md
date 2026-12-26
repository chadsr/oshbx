# `skills` plugin

The skills of the host, `$HOME/.agents/skills`, for what runs in the sandbox.

- **Needs on the host** `$HOME/.agents/skills`, a directory of skills.
  Without it every push warns that the sandbox runs without skills.
- **Needs in the sandbox** nothing.
  It has no layer, and it declares neither a volume nor a mount nor a network rule.
- **Declares** in `plugin.conf` `clean skills_clean` and `copy ~/.agents/skills /sandbox/.agents/skills`.
  `sandbox.sh` defines `oshbx_skills_clean`, which runs before the copy at each push.

Turn it on with `oshbx plugins enable skills`.
The [skills](https://chadsr.github.io/oshbx/plugins/skills.html) page of the docs has more.
