# shellcheck shell=bash

oshbx_mount docker-mcp-downloads /mnt/mcp-downloads ro

# shellcheck disable=SC2034
docker_mcp_diagnose() {
  if curl -fsS -m 2 http://127.0.0.1:8811/health >/dev/null 2>&1; then
    echo "ok    Docker MCP gateway"
  else
    echo "FAIL  Docker MCP gateway: nothing answers on port 8811 of the host; run the gateway as the README says"
    DIAG_FAILED=1
  fi
}
