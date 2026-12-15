#!/usr/bin/env bash
#
# install-docker-hermes.sh
#
# Prepare a plain Ubuntu host (22.04 / 24.04) as an AI application instance:
#   - Docker Engine + Docker Compose plugin (official Docker repo)
#   - Hermes Agent installed NATIVELY on the host (not in Docker, ~/.hermes)
#
# Idempotent: safe to re-run.
#
# Usage:
#   chmod +x install-docker-hermes.sh
#   ./install-docker-hermes.sh
#
# Env vars:
#   RUN_USER               user to add to the docker group + install Hermes for
#                          (default: the invoking sudo user, else current user)
#   SKIP_DOCKER=1          do not install/touch Docker
#   SKIP_HERMES=1          do not install Hermes
#   HERMES_CHANNEL         stable (default) | main
#   HERMES_NON_INTERACTIVE=1  install Hermes without the setup wizard

set -euo pipefail

log()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m[!] %s\033[0m\n' "$*"; }

if [[ $EUID -eq 0 ]]; then
  SUDO=""
  RUN_USER="${RUN_USER:-root}"
else
  SUDO="sudo"
  RUN_USER="${RUN_USER:-${SUDO_USER:-$USER}}"
fi
export DEBIAN_FRONTEND=noninteractive

# Run a command as RUN_USER (no-op wrapper when RUN_USER is root/self).
run_as_user() {
  if [[ "$RUN_USER" == "root" || "$RUN_USER" == "$USER" ]]; then
    bash -lc "$*"
  else
    $SUDO -u "$RUN_USER" -H bash -lc "$*"
  fi
}

# ---------------------------------------------------------------------------
# 1. Base packages
# ---------------------------------------------------------------------------
log "Installing base packages"
$SUDO apt-get update -y
$SUDO apt-get install -y ca-certificates curl gnupg lsb-release git jq openssl

# ---------------------------------------------------------------------------
# 2. Docker Engine + Compose plugin (official Docker repo)
# ---------------------------------------------------------------------------
if [[ "${SKIP_DOCKER:-0}" == "1" ]]; then
  log "SKIP_DOCKER=1 set; not touching Docker"
elif command -v docker >/dev/null 2>&1; then
  log "Docker already present: $(docker --version)"
else
  log "Installing Docker Engine + Docker Compose plugin"
  $SUDO install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | $SUDO gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
  $SUDO chmod a+r /etc/apt/keyrings/docker.gpg

  # shellcheck disable=SC1091
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    | $SUDO tee /etc/apt/sources.list.d/docker.list >/dev/null

  $SUDO apt-get update -y
  $SUDO apt-get install -y docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin
fi

$SUDO systemctl enable --now docker
if id -u "$RUN_USER" >/dev/null 2>&1 && [[ "$RUN_USER" != "root" ]]; then
  $SUDO usermod -aG docker "$RUN_USER" || true
fi
docker --version
docker compose version

# ---------------------------------------------------------------------------
# 3. Hermes Agent — native install into ~/.hermes
# ---------------------------------------------------------------------------
if [[ "${SKIP_HERMES:-0}" == "1" ]]; then
  log "SKIP_HERMES=1 set; not installing Hermes"
else
  hermes_args=(--channel "${HERMES_CHANNEL:-stable}")
  [[ "${HERMES_NON_INTERACTIVE:-0}" == "1" ]] && hermes_args+=(--non-interactive)

  if run_as_user 'command -v hermes >/dev/null 2>&1'; then
    log "Hermes already present for $RUN_USER: $(run_as_user 'hermes --version' | head -1)"
  else
    log "Installing Hermes Agent for $RUN_USER (channel: ${HERMES_CHANNEL:-stable})"
    # NOTE: install.sh is run as the target user, WITHOUT sudo, so it lands in
    # that user's ~/.hermes and wires their shell PATH.
    run_as_user "curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash -s -- ${hermes_args[*]}"
  fi

  log "Hermes version:"
  # shellcheck disable=SC2016  # single quotes so $HOME expands in the target user's shell
  run_as_user 'export PATH="$HOME/.local/bin:$PATH"; hermes --version || true'
fi

# ---------------------------------------------------------------------------
# 4. Done + next steps
# ---------------------------------------------------------------------------
log "Host prep complete."
cat <<EOF

Next:
  1. Re-login (or run 'newgrp docker') so $RUN_USER can use docker without sudo.
  2. Open a new login shell so ~/.local/bin (the hermes launcher) is on PATH.
  3. Configure Hermes:   hermes setup   &&   hermes doctor
  4. Deploy the apps:    ./scripts/deploy-openwebui.sh
                         ./scripts/deploy-mcp-finance-demo.sh

EOF
if [[ "$RUN_USER" != "root" ]] && ! id -nG "$RUN_USER" 2>/dev/null | grep -qw docker; then
  warn "Could not confirm $RUN_USER is in the docker group — check 'id -nG $RUN_USER'."
fi
