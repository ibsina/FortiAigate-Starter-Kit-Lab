#!/usr/bin/env bash
#
# setup-ai-app-instance.sh
#
# One-shot installer for the AI application instance: runs the three stage
# scripts in order.
#
#   1. install-docker-hermes.sh     Docker Engine + Compose + Hermes Agent (native)
#   2. deploy-openwebui.sh          Open WebUI container on :3000
#   3. deploy-mcp-finance-demo.sh   mcp-finance-demo MCP servers on :8000/:8001
#
# Idempotent: safe to re-run.
#
# Usage:
#   chmod +x setup-ai-app-instance.sh
#   ./setup-ai-app-instance.sh
#
# Env vars (see each stage script for the full list):
#   SKIP_DOCKER=1 SKIP_HERMES=1   skip parts of stage 1
#   SKIP_OPENWEBUI=1             skip stage 2
#   SKIP_MCP=1                   skip stage 3
#   OPENWEBUI_PORT, MCP_DIR, SMOKE, HERMES_CHANNEL, HERMES_NON_INTERACTIVE, ...

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n\033[1;36m### %s\033[0m\n' "$*"; }

log "Stage 1/3 — Docker + Compose + Hermes Agent (native)"
"$HERE/install-docker-hermes.sh"

if [[ "${SKIP_OPENWEBUI:-0}" == "1" ]]; then
  log "Stage 2/3 — Open WebUI: skipped (SKIP_OPENWEBUI=1)"
else
  log "Stage 2/3 — Open WebUI (Docker)"
  # Run as the current user; the stage scripts use sudo for docker internally,
  # so this works even before the docker-group re-login. Keeps ~ = your home.
  "$HERE/deploy-openwebui.sh" || \
    { printf '\n[!] Open WebUI deploy failed — see the output above.\n' >&2; exit 1; }
fi

if [[ "${SKIP_MCP:-0}" == "1" ]]; then
  log "Stage 3/3 — mcp-finance-demo: skipped (SKIP_MCP=1)"
else
  log "Stage 3/3 — mcp-finance-demo MCP servers (Docker)"
  "$HERE/deploy-mcp-finance-demo.sh" || \
    { printf '\n[!] MCP demo deploy failed — see the output above.\n' >&2; exit 1; }
fi

log "Done."
cat <<'EOF'

Verify:
  docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
  curl -s -o /dev/null -w 'OpenWebUI %{http_code}\n' http://localhost:3000/
  hermes --version && hermes doctor

Then open http://<instance-ip>:3000/ and create the first admin account.
EOF
