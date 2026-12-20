# Tasks

Each scenario of the delta gets a test named after it, in `tests/bundled-plugins.bats`.
Each task ends with a command that runs in a checkout without Docker and without a gateway.
`tests/image.sh` compares each fragment in the final image with the file of its plugin.
It doesn't change.
CI runs it in Test (sandbox images) on each pull request.

## 1. The limit of a call

- [x] 1.1 In `plugins/docker-mcp/image`, add the limit to the three fragments of design 1:
      `"timeout": { "execution": 300000 }` in `MCP_GATEWAY.opencode.json`,
      `"timeout": 300000` in `MCP_GATEWAY.claude.json`, and `tool_timeout_sec = 300` in `MCP_GATEWAY.codex.toml`.
      Verify that `jq -r .timeout.execution plugins/docker-mcp/image/MCP_GATEWAY.opencode.json`
      and `jq -r .timeout plugins/docker-mcp/image/MCP_GATEWAY.claude.json` print `300000`,
      and that `grep -c '^tool_timeout_sec = 300$' plugins/docker-mcp/image/MCP_GATEWAY.codex.toml` prints `1`.
- [x] 1.2 In `tests/bundled-plugins.bats`, add the tests of `The limit in OpenCode`, `The limit in Claude Code`,
      `The limit in Codex` and `One limit`, beside those of `The layer of docker-mcp`.
      Each reads the file of the plugin, with `jq` and `grep` as their neighbours do.
      `One limit` divides the two numbers of milliseconds by 1000 and compares the three.
      Give the expected text of `The server in Codex` its new line.
      Verify that `bats --print-output-on-failure -f 'docker-mcp' tests/bundled-plugins.bats` passes.
- [x] 1.3 In `plugins/docker-mcp/README.md` and `docs/src/plugins/docker-mcp.md`,
      add the section `The limit of a call` after `The fixed list`, as design 3 gives,
      and in `tests/bundled-plugins.bats` the test of `A limit of their own`.
      Verify that `hk check plugins/docker-mcp/README.md docs/src/plugins/docker-mcp.md tests/bundled-plugins.bats`
      passes, that `mdbook build docs` passes, and that the command of 1.2 passes.

## 2. The whole

- [x] 2.1 Run `hk check --all`, `openspec validate oshbx-docker-mcp-call-limit --strict` and `make test`.
      Verify that each passes.

## Workflow follow-up

- A floor for the MCP servers of every plugin, in the scripts of the fixed list,
  is a change of `bundled-harnesses` on its own.
