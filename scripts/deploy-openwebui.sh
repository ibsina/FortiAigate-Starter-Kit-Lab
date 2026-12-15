#!/usr/bin/env bash
#
# deploy-openwebui.sh
#
# Deploy Open WebUI (the official image) as a Docker container on this host.
# Persists data in the 'open-webui' volume and uses a fixed WEBUI_SECRET_KEY so
# sessions survive container recreation.
#
# Idempotent: re-running recreates the container against the same volume.
#
# Usage:
#   chmod +x deploy-openwebui.sh
#   ./deploy-openwebui.sh
#
# Env vars:
#   OPENWEBUI_PORT     host port for the UI           (default: 3000)
#   OPENWEBUI_IMAGE    image tag                      (default: ghcr.io/open-webui/open-webui:main)
#   WEBUI_SECRET_KEY   fixed secret key               (default: generated once, cached in
#                                                      ~/.openwebui.env so restarts reuse it)
#   WEBUI_VOLUME       named volume                   (default: open-webui)

set -euo pipefail

log()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m[!] %s\033[0m\n' "$*"; }

PORT="${OPENWEBUI_PORT:-3000}"
IMAGE="${OPENWEBUI_IMAGE:-ghcr.io/open-webui/open-webui:main}"
VOLUME="${WEBUI_VOLUME:-open-webui}"
KEY_FILE="${HOME}/.openwebui.env"

if [[ $EUID -eq 0 ]]; then SUDO=""; else SUDO="sudo"; fi

if ! command -v docker >/dev/null 2>&1; then
  warn "docker not found. Run scripts/install-docker-hermes.sh first."
  exit 1
fi

# --- secret key: reuse a fixed one across restarts -------------------------
if [[ -n "${WEBUI_SECRET_KEY:-}" ]]; then
  KEY="$WEBUI_SECRET_KEY"
elif [[ -f "$KEY_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$KEY_FILE"
  KEY="${WEBUI_SECRET_KEY:-$(openssl rand -hex 32)}"
else
  KEY="$(openssl rand -hex 32)"
fi
umask 077
printf 'WEBUI_SECRET_KEY=%s\n' "$KEY" > "$KEY_FILE"
log "Using WEBUI_SECRET_KEY from ${KEY_FILE} (keep it; without it users get logged out on restart)"

# --- (re)create the container ----------------------------------------------
if $SUDO docker ps -a --format '{{.Names}}' | grep -qx open-webui; then
  log "Removing existing 'open-webui' container (volume is kept)"
  $SUDO docker rm -f open-webui >/dev/null
fi

log "Starting Open WebUI on port ${PORT}"
$SUDO docker run -d \
  -p "${PORT}:8080" \
  --add-host=host.docker.internal:host-gateway \
  -v "${VOLUME}:/app/backend/data" \
  -e WEBUI_SECRET_KEY="$KEY" \
  --name open-webui \
  --restart always \
  "$IMAGE"

log "Waiting for the UI to answer on :${PORT}"
for _ in $(seq 60); do
  code="$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${PORT}/" || true)"
  [[ "$code" == "200" ]] && break
  sleep 2
done

$SUDO docker ps --filter name=open-webui --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
code="$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${PORT}/" || true)"
if [[ "$code" == "200" ]]; then
  log "Open WebUI is up: http://<instance-ip>:${PORT}/  (create the first admin account)"
else
  warn "UI not answering yet (last HTTP ${code}). Check: docker logs open-webui | tail -20"
fi
