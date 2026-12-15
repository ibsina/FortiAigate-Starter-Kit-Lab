#!/usr/bin/env bash
#
# install-docker-nvidia-gpu.sh
#
# Install Docker Engine + Docker Compose and enable NVIDIA GPU passthrough into
# containers (docker run --gpus all) on Ubuntu 22.04 / 24.04.
#
# Verified on AWS g6e.2xlarge (NVIDIA L40S, 46 GB), Ubuntu 22.04.5,
# kernel 6.8.0-1066-aws. Idempotent: safe to re-run.
#
# Usage:
#   chmod +x install-docker-nvidia-gpu.sh
#   ./install-docker-nvidia-gpu.sh
#   NVIDIA_DRIVER=nvidia-driver-620-open ./install-docker-nvidia-gpu.sh
#
# Env vars:
#   NVIDIA_DRIVER   Driver metapackage to install (default: auto-detect via
#                   ubuntu-drivers; falls back to nvidia-driver-620-open)
#   SKIP_DRIVER=1   Do not touch the NVIDIA driver (already installed)
#   RUN_USER        User to add to the docker group (default: invoking user)

set -euo pipefail

log() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m[!] %s\033[0m\n' "$*"; }

if [[ $EUID -eq 0 ]]; then
  SUDO=""
  RUN_USER="${RUN_USER:-root}"
else
  SUDO="sudo"
  RUN_USER="${RUN_USER:-${SUDO_USER:-$USER}}"
fi

export DEBIAN_FRONTEND=noninteractive

# ---------------------------------------------------------------------------
# 1. Base packages
# ---------------------------------------------------------------------------
log "Installing base packages"
$SUDO apt-get update -y
$SUDO apt-get install -y ca-certificates curl gnupg lsb-release

# ---------------------------------------------------------------------------
# 2. Docker Engine + Compose plugin (official Docker repo)
# ---------------------------------------------------------------------------
if command -v docker >/dev/null 2>&1; then
  log "Docker already present: $(docker --version)"
else
  log "Installing Docker Engine + Docker Compose plugin"
  $SUDO install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | $SUDO gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
  $SUDO chmod a+r /etc/apt/keyrings/docker.gpg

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
# 3. NVIDIA driver
# ---------------------------------------------------------------------------
if [[ "${SKIP_DRIVER:-0}" != "1" ]]; then
  if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    log "NVIDIA driver already working: $(nvidia-smi --query-gpu=driver_version --format=csv,noheader)"
  else
    log "Installing NVIDIA driver"
    if ! command -v ubuntu-drivers >/dev/null 2>&1; then
      $SUDO apt-get install -y ubuntu-drivers-common || true
    fi

    DRIVER="${NVIDIA_DRIVER:-}"
    if [[ -z "$DRIVER" ]]; then
      DRIVER="$(ubuntu-drivers devices 2>/dev/null \
        | awk '/recommended/ {print $3; exit}')" || true
    fi
    if [[ -z "${DRIVER:-}" ]]; then
      warn "Could not auto-detect a driver; falling back to nvidia-driver-620-open"
      DRIVER="nvidia-driver-620-open"
    fi

    log "Installing $DRIVER + headers for $(uname -r)"
    $SUDO apt-get install -y "linux-headers-$(uname -r)" "$DRIVER"
  fi
else
  log "SKIP_DRIVER=1 set; not touching the NVIDIA driver"
fi

$SUDO modprobe nvidia || true
log "DKMS status:"
dkms status || true

if ! nvidia-smi >/dev/null 2>&1; then
  warn "nvidia-smi still failing. Check 'dkms status' for 'installed' on $(uname -r)"
  warn "and that linux-headers-$(uname -r) installed cleanly."
fi

# ---------------------------------------------------------------------------
# 4. NVIDIA Container Toolkit
# ---------------------------------------------------------------------------
log "Installing NVIDIA Container Toolkit"
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | $SUDO gpg --batch --yes --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  | $SUDO tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null

$SUDO apt-get update -y
$SUDO apt-get install -y nvidia-container-toolkit

$SUDO nvidia-ctk runtime configure --runtime=docker
$SUDO systemctl restart docker

# ---------------------------------------------------------------------------
# 5. Boot persistence
# ---------------------------------------------------------------------------
log "Configuring module autoload + persistenced"
printf "nvidia\nnvidia_uvm\nnvidia_modeset\nnvidia_drm\n" \
  | $SUDO tee /etc/modules-load.d/nvidia.conf >/dev/null
$SUDO systemctl enable nvidia-persistenced >/dev/null 2>&1 || true

# ---------------------------------------------------------------------------
# 6. Smoke test
# ---------------------------------------------------------------------------
log "Smoke test: docker run --gpus all"
if $SUDO docker run --rm --gpus all nvidia/cuda:12.6.3-base-ubuntu22.04 nvidia-smi -L; then
  log "SUCCESS: GPU is available inside containers."
else
  warn "GPU passthrough failed — see DOCKER-NVIDIA-GPU.md section 8 (Troubleshooting)."
  exit 1
fi

if [[ "$RUN_USER" != "root" ]]; then
  log "Done. Re-login (or 'newgrp docker') so $RUN_USER can run docker without sudo."
fi
