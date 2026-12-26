# Bundled plugins

A plugin is a directory under `~/.config/oshbx/plugins/`.
Links to a directory elsewhere work too.
A harness is a plugin that runs an agent.
A credential plugin gives `oshbx setup` the key of a provider.
`oshbx plugins credential default NAME` says which one `oshbx setup` asks.
A plugin is on when `plugins=` in `config` names it.
Bundled plugins work the same way as your own.
A bundled plugin without a `plugin.sh` doesn't run code of its own on your machine.
The bundled plugins that have one are `docker`, `podman`, `pass`, `keychain-macos`,
`secret-service-linux` and `openspec`.
Each bundled one has a page of its own:

| Kind | Name | What it adds | Key |
| --- | --- | --- | --- |
| Harness | [opencode](plugins/opencode.md) | OpenCode, which runs an agent | one of the keys of the providers below |
| Harness | [claude](plugins/claude.md) | Claude Code, which runs an agent | `ANTHROPIC_API_KEY` |
| Harness | [codex](plugins/codex.md) | Codex, which runs an agent | `OPENAI_API_KEY` |
| Plugin | [docker](plugins/docker.md) | Builds the sandbox image and the volumes a plugin mounts, with Docker | |
| Plugin | [podman](plugins/podman.md) | Builds the sandbox image and the volumes a plugin mounts, with Podman | |
| Plugin | [mise](plugins/mise.md) | The tools of a repository, installed by mise | |
| Plugin | [uv](plugins/uv.md) | The dependencies of a uv project, installed from its lockfile | |
| Plugin | [pnpm](plugins/pnpm.md) | The dependencies of a pnpm project, installed from its lockfile | |
| Plugin | [npm](plugins/npm.md) | The dependencies of an npm project, installed from its lockfile | |
| Plugin | [openspec](plugins/openspec.md) | The OpenSpec store a repository declares | |
| Credential plugin | [pass](plugins/pass.md) | Provider credentials from `pass` | |
| Credential plugin | [keychain-macos](plugins/keychain-macos.md) | Provider credentials from the keychain of macOS | |
| Credential plugin | [secret-service-linux](plugins/secret-service-linux.md) | Provider credentials from the Secret Service of Linux | |
| Plugin | [github](plugins/github.md) | `gh` and `git` on GitHub as the user, with the token kept by OpenShell, and a rule that asks before a write on GitHub | `GH_TOKEN` |
| Plugin | [docker-mcp](plugins/docker-mcp.md) | The tools of a Docker MCP Gateway on the host | `MCP_GATEWAY_AUTH_TOKEN` |
| Plugin | [skills](plugins/skills.md) | The skills of `~/.agents/skills` | |
| Plugin | [anthropic](plugins/anthropic.md) | The profile of the Anthropic API | `ANTHROPIC_API_KEY` |
| Plugin | [zai-coding-plan](plugins/zai-coding-plan.md) | The profile of the Z.ai coding plan | `ZAI_CODING_PLAN_API_KEY` |
| Plugin | [openai](plugins/openai.md) | The profile of the OpenAI API | `OPENAI_API_KEY` |
| Plugin | [opencode-console](plugins/opencode-console.md) | The profile of the OpenCode Console | `OPENCODE_API_KEY` |
| Plugin | [ollama-cloud](plugins/ollama-cloud.md) | The profile of Ollama Cloud | `OLLAMA_API_KEY` |
| Plugin | [zai](plugins/zai.md) | The profile of the Z.ai API outside the coding plan | `ZAI_API_KEY` |

## Turn one on

`oshbx plugins enable NAME...` turns plugins on, bundled or your own, by adding them to `plugins=` in `config`.
`oshbx plugins disable NAME...` turns them off by removing them from that line.
The directory of the plugin stays.
A provider of the plugin stays in OpenShell, and `disable` prints how to delete it.

Turn on the harness you want, a driver such as `docker` or `podman`,
and the plugins that bring the keys your agent needs:

```sh
oshbx plugins enable claude docker pass anthropic
```

`oshbx plugins` lists every bundled plugin with `on` or `off`.

To write your own, see [Writing a plugin](writing-a-plugin.md).
