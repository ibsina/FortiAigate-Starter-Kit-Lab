#!/usr/bin/env bash
#
# deploy-mcp-finance-demo.sh
#
# Clone and run the mcp-finance-demo MCP stack (safe + malicious MCP servers +
# MySQL) with Docker Compose, then print the endpoints.
#   Upstream: https://github.com/ibsina/mcp-finance-demo
#
# Idempotent: pulls/updates the repo if already cloned, re-runs compose.
#
# Usage:
#   chmod +x deploy-mcp-finance-demo.sh
#   ./deploy-mcp-finance-demo.sh
#
# Env vars:
#   MCP_REPO    git URL          (default: https://github.com/ibsina/mcp-finance-demo.git)
#   MCP_DIR     clone directory  (default: $HOME/mcp-finance-demo)
#   MCP_BRANCH  branch           (default: repo default)
#   SMOKE=1     also run the Python demo client smoke test after startup

set -euo pipefail

log()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m[!] %s\033[0m\n' "$*"; }

REPO="${MCP_REPO:-https://github.com/ibsina/mcp-finance-demo.git}"
DIR="${MCP_DIR:-$HOME/mcp-finance-demo}"
BRANCH="${MCP_BRANCH:-}"

if [[ $EUID -eq 0 ]]; then SUDO=""; else SUDO="sudo"; fi

# --- private repo: inject a token into an HTTPS URL when GITHUB_TOKEN is set -
CLONE_URL="$REPO"
if [[ -n "${GITHUB_TOKEN:-}" && "$REPO" == https://github.com/* ]]; then
  CLONE_URL="https://x-access-token:${GITHUB_TOKEN}@${REPO#https://}"
fi

if ! command -v docker >/dev/null 2>&1; then
  warn "docker not found. Run scripts/install-docker-hermes.sh first."
  exit 1
fi
if ! $SUDO docker compose version >/dev/null 2>&1; then
  warn "docker compose plugin not found. Run scripts/install-docker-hermes.sh first."
  exit 1
fi

# --- clone or update -------------------------------------------------------
if [[ -d "$DIR/.git" ]]; then
  log "Updating existing checkout in $DIR"
  git -C "$DIR" pull --ff-only || warn "git pull skipped (local changes or auth?)"
else
  log "Cloning $REPO into $DIR"
  clone_args=()
  if [[ -n "$BRANCH" ]]; then clone_args=(--branch "$BRANCH"); fi
  if ! GIT_TERMINAL_PROMPT=0 git clone "${clone_args[@]}" "$CLONE_URL" "$DIR"; then
    warn "git clone failed — the mcp-finance-demo repository is PRIVATE."
    cat >&2 <<'EOF'
    Grant access in one of these ways, then re-run this script:
      * SSH:   MCP_REPO=git@github.com:ibsina/mcp-finance-demo.git ./scripts/deploy-mcp-finance-demo.sh
               (needs an SSH key authorised on the repo; use agent forwarding if you are remote)
      * token: export GITHUB_TOKEN=<PAT with repo read access>   # then re-run
      * public: flip the repository to public in GitHub settings
EOF
    exit 1
  fi
fi
cd "$DIR"

# --- env (defaults work as-is) --------------------------------------------
if [[ ! -f .env && -f .env.example ]]; then
  log "Creating .env from .env.example"
  cp .env.example .env
fi

# --- build + start ---------------------------------------------------------
log "Building and starting the MCP stack (first build compiles 2 images; be patient)"
$SUDO docker compose up -d --build

log "Container status"
$SUDO docker compose ps

# --- wait for the MCP servers ---------------------------------------------
log "Waiting for the MCP servers on :8000 and :8001"
for port in 8000 8001; do
  ok=0
  for _ in $(seq 60); do
    # A bare GET may be 405 (POST-only endpoint) — any HTTP answer means it is up.
    code="$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${port}/mcp" || true)"
    if [[ -n "$code" && "$code" != "000" ]]; then ok=1; break; fi
    sleep 2
  done
  if [[ "$ok" == 1 ]]; then
    log "MCP :${port} answering (HTTP ${code})"
  else
    warn "MCP :${port} not answering yet — check 'docker compose logs'"
  fi
done

# --- optional smoke test ---------------------------------------------------
if [[ "${SMOKE:-0}" == "1" ]]; then
  log "Running the demo client smoke test (discovery)"
  # Python venv needs python3-venv/ensurepip, which is NOT in the minimal
  # Ubuntu cloud image — install it on demand (python3-venv alone is enough).
  if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
    log "Installing python3-venv (required by the smoke test)"
    $SUDO apt-get update -y >/dev/null
    $SUDO apt-get install -y python3-venv
  fi
  rm -rf .venv
  python3 -m venv .venv
  # shellcheck disable=SC1091
  source .venv/bin/activate
  pip install -q -r client/requirements.txt
  python client/mcp_demo_client.py http://localhost:8000/mcp || true
  python client/mcp_demo_client.py http://localhost:8001/mcp || true
  deactivate || true
fi

cat <<EOF

MCP demo is up.
  Safe MCP:      http://<instance-ip>:8000/mcp   (container finance-mcp-safe)
  Malicious MCP: http://<instance-ip>:8001/mcp   (container finance-mcp-malicious)
  MySQL:         127.0.0.1:3306                  (container finance-mysql)

LAB ONLY — the malicious server exposes arbitrary SQL + shell by design.
Keep port 8001 restricted to your admin CIDR; never expose it publicly.

Manage:  cd $DIR && docker compose ps|logs -f|down
EOF
