# AI Application Instance on Ubuntu (AWS EC2)

Guide to turning a **fresh Ubuntu EC2 instance** into the AI **application** host
for a Secure-AI workshop. It installs four things:

| Component | How it runs | Port(s) |
|---|---|---|
| **Hermes Agent** | natively on the host (`~/.hermes`) — **not** in Docker | CLI (optional gateway) |
| **Docker Engine + Docker Compose** | host packages | — |
| **Open WebUI** | Docker container (`open-webui`) | `3000` |
| **mcp-finance-demo** — safe + malicious MCP servers + MySQL | Docker Compose project | `8000`, `8001`, `3306` (loopback) |

This is the **application-side** companion to the repo's other guides. The
[Docker + NVIDIA GPU guide](DOCKER-NVIDIA-GPU.md) and
[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) build a **GPU** host that runs
**FortiAIGate** — the AI gateway / guardrail that inspects the model traffic and
MCP tool calls this instance produces. This instance needs **no GPU**; a
general-purpose instance is enough.

Verified end-to-end on an AWS **t3.large** (2 vCPU, 8 GB) running Ubuntu
**24.04.5 LTS**: Docker `29.10.2`, Docker Compose `v5.8.1`, Hermes Agent
`v1.0.4` (native install), all four containers up — `open-webui` (`:3000`) and
`finance-mysql` reporting `healthy`, plus `finance-mcp-safe` (`:8000`) and
`finance-mcp-malicious` (`:8001`). The bundled MCP client discovered 10 tools on
the safe server and 4 (including `run_sql` / `run_shell`) on the malicious one.

```
   AI application instance (this guide)          AI gateway instance (other guides)
   ┌──────────────────────────────────┐          ┌──────────────────────────────┐
   │  Hermes Agent   (host, native)   │  LLM /   │  FortiAIGate  (Docker, GPU)  │
   │  Open WebUI     (Docker :3000)   │ ───────▶ │   guardrail · DLP · gateway  │
   │  MCP servers    (Docker :8000/1) │  MCP     │   Triton · vLLM              │
   └──────────────────────────────────┘          └──────────────────────────────┘
```

> Run everything as a user with `sudo` (e.g. `ubuntu`). Commands are copy-paste
> ready for a clean install and re-running them is safe (idempotent).

---

## What's in this repo

| Document | Covers |
|---|---|
| [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) | Docker + NVIDIA GPU on the host — do this first **only** if the instance is the GPU/FortiAIGate host |
| [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | Deploying FortiAIGate on that GPU host |
| **AI-APP-INSTANCE.md** (this file) | Hermes (native) + Docker/Compose + Open WebUI + the mcp-finance-demo MCP servers on a plain Ubuntu EC2 instance |
| [`scripts/install-docker-hermes.sh`](scripts/install-docker-hermes.sh) | Docker Engine + Compose + Hermes Agent (host prep) |
| [`scripts/deploy-openwebui.sh`](scripts/deploy-openwebui.sh) | Open WebUI container |
| [`scripts/deploy-mcp-finance-demo.sh`](scripts/deploy-mcp-finance-demo.sh) | Clone + run the mcp-finance-demo stack |
| [`scripts/setup-ai-app-instance.sh`](scripts/setup-ai-app-instance.sh) | Runs all of the above in order — the one-shot installer |

This file assumes the EC2 instance **already exists** (prerequisite). It targets
Ubuntu 22.04 LTS and 24.04 LTS; the commands are identical on both, and the
end-to-end run recorded above was on 24.04 x86_64.

---

## 1. Prerequisites

**The instance.** You already have it deployed. Recommended shape for a demo
that runs all four components together:

| Setting | Value |
|---|---|
| AMI | Ubuntu Server 22.04 LTS **or** 24.04 LTS |
| Instance type | `t3.large` (2 vCPU / 8 GB) minimum, `t3.xlarge` (4 vCPU / 16 GB) comfortable |
| Root volume | 30 GB gp3 minimum (Open WebUI + MySQL + images pull ~10 GB) |
| SSH | key pair, user `ubuntu` |

Docker, Hermes and Open WebUI need **outbound internet** (APT mirrors, Docker
Hub, `ghcr.io`, GitHub, `astral.sh`/PyPI). No inbound rule needs to exist beyond
SSH for the base install; the app ports below are opened only when you want to
reach the UI from your laptop.

> **Outbound internet is a hard requirement.** If the instance sits in a private
> subnet, it must have a route to a **NAT gateway**; if it sits in a public
> subnet it must actually have a **public IPv4 address** (assign one at launch or
> attach an Elastic IP) — a subnet whose route table points at an internet
> gateway does **not** give an instance without a public IP any egress. Symptom
> when this is wrong: `apt-get`/`curl`/`git` hang, and `curl -fsSL
> https://download.docker.com/...` times out. Confirm with
> `curl -sS -o /dev/null -w '%{http_code}\n' https://github.com` → `200`.

**Security group — inbound** (adjust the source CIDRs; never open these to
`0.0.0.0/0` in a shared account):

| Port | Purpose | Suggested source |
|---|---|---|
| `22` | SSH | your admin CIDR (e.g. your `176.23.0.0/16`) |
| `3000` | Open WebUI | your admin CIDR |
| `8000` | MCP — **safe** server | your admin CIDR |
| `8001` | MCP — **malicious** server (lab only) | your admin CIDR — **never public** |
| `8080` | optional: a local model/agent backend | your admin CIDR |

**Base packages:**

```bash
sudo apt-get update -y
sudo apt-get install -y ca-certificates curl gnupg git jq
```

Confirm the basics:

```bash
lsb_release -a 2>/dev/null || . /etc/os-release && echo "$PRETTY_NAME"
nproc; free -h; df -h /
```

---

## 2. Docker Engine + Docker Compose

Install from Docker's **official** APT repository (not the `docker.io` snap or
Ubuntu package) so Compose v2 is available as `docker compose`:

```bash
# Docker GPG key
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  | sudo gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

# Docker APT repo
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

# Install
sudo apt-get update -y
sudo apt-get install -y docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin

# Enable at boot + start now, and let your user run docker without sudo
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

Verify (re-login or `newgrp docker` first if `docker` still prompts for sudo):

```bash
docker --version
docker compose version
systemctl is-enabled docker && systemctl is-active docker
docker run --rm hello-world
```

---

## 3. Hermes Agent — natively on the host (not Docker)

Hermes is installed into the user's home (`~/.hermes`) with the official shell
installer. Do **not** run it in a container for this workshop: it needs your
home directory, your shell, and host tool access.

```bash
# As the normal user (NOT with sudo) so it lands in ~/.hermes
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash
```

The installer bootstraps its own Python/`uv`, clones the source to
`~/.hermes/hermes-agent`, publishes the `hermes` launcher into `~/.local/bin`
and runs the interactive **setup wizard** (model provider + API key). If you run
it non-interactively, add `--non-interactive` and configure later:

```bash
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash -s -- --non-interactive
```

Make sure `~/.local/bin` is on `PATH` (the installer wires your shell rc; open a
new shell), then finish configuration:

```bash
exec "$SHELL" -l            # pick up ~/.local/bin if `hermes` is not found yet

hermes setup                # provider + API key wizard (writes ~/.hermes/.env)
hermes model                # pick the model
hermes doctor               # health check
hermes chat -q "reply with OK"   # end-to-end smoke test
```

Key paths and notes:

- Config: `~/.hermes/config.yaml` · secrets only in `~/.hermes/.env`.
- API keys can also be added by hand to `~/.hermes/.env`
  (e.g. `OPENROUTER_API_KEY=...`) instead of the wizard.
- Optional surfaces: `hermes dashboard` (web admin), `hermes proxy` (an
  OpenAI-compatible local endpoint — handy to back Open WebUI with the same
  OAuth/provider you signed Hermes into).
- Verify with `hermes doctor` and `hermes --version`.

---

## 4. Open WebUI on Docker

Run the official image with a persisted volume and a fixed secret key. Generate
the key **once** and keep it — without it every recreated container logs
everyone out.

```bash
# One-time secret key (reuse the same value on restarts)
WEBUI_SECRET_KEY="$(openssl rand -hex 32)"
echo "WEBUI_SECRET_KEY=$WEBUI_SECRET_KEY"   # store it somewhere safe

docker run -d \
  -p 3000:8080 \
  --add-host=host.docker.internal:host-gateway \
  -v open-webui:/app/backend/data \
  -e WEBUI_SECRET_KEY="$WEBUI_SECRET_KEY" \
  --name open-webui \
  --restart always \
  ghcr.io/open-webui/open-webui:main
```

Notes:

- `-p 3000:8080` → the UI is on port **3000**; keep the container side at
  **8080** (the app's real port). `3000:3000` never loads.
- `-v open-webui:/app/backend/data` holds chats, users and settings. Never run
  without it.
- `--add-host=host.docker.internal:host-gateway` lets the container reach
  services on the host (e.g. a local model server).
- Variant tags: `:main` (all-in-one), `:slim` (~197 MB, no bundled models),
  `:cuda` / `:ollama`. Use `:slim` if disk is tight.

Verify the container:

```bash
docker ps --filter name=open-webui
docker logs open-webui 2>&1 | tail -5      # wait for "Uvicorn running on http://0.0.0.0:8080"
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:3000/   # 200
```

Then open `http://<instance-public-ip>:3000/` and create the **first admin
account** (the first sign-up becomes the administrator).

**Connect a model.** In **Admin settings → Connections** add an
OpenAI-compatible provider — your own key/URL, a local Ollama/vLLM server, or an
**AI gateway** such as FortiAIGate's `/ai` endpoint if you deployed one (see
[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) to deploy it and
[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) to create the virtual
key and model the connection needs). Once a connection is healthy the
model appears in the chat picker.

**Backing Open WebUI with Hermes** (optional, same instance): run `hermes proxy`
on the host — it exposes an OpenAI-compatible endpoint backed by your OAuth
provider — and point an Open WebUI connection at
`http://host.docker.internal:<proxy-port>/v1`. No extra API key needed.

---

## 5. mcp-finance-demo — the MCP servers

Two MCP servers over a simulated finance DB, built to be **inspected and
blocked** by an MCP-aware control (FortiWeb MCP Security / FortiAIGate tool
scanning). Upstream:
<https://github.com/ibsina/mcp-finance-demo>.

**Getting the code — the repository is private.** Anonymous
`https://` clone fails with `could not read Username for 'https://github.com'`.
Pick one:

```bash
# A) SSH (key authorised on the repo; use agent forwarding if you are remote)
git clone git@github.com:ibsina/mcp-finance-demo.git

# B) Personal access token (repo read scope)
git clone https://x-access-token:$GITHUB_TOKEN@github.com/ibsina/mcp-finance-demo.git

# C) Make the repository public in GitHub settings, then the plain HTTPS URL works
git clone https://github.com/ibsina/mcp-finance-demo.git
```

Then bring up the stack:

```bash
cd mcp-finance-demo
cp -n .env.example .env              # defaults work out of the box
docker compose up -d --build
docker compose ps
```

Endpoints (Streamable HTTP, JSON-RPC 2.0):

| Server | Container | Endpoint | Tools |
|---|---|---|---|
| Safe MCP | `finance-mcp-safe` | `http://<host>:8000/mcp` | parameterised, read-only reporting tools; **no** SQL, shell or PII |
| Malicious MCP | `finance-mcp-malicious` | `http://<host>:8001/mcp` | the same surface **plus** `run_sql` (arbitrary SQL) and `run_shell` (arbitrary command execution) |
| MySQL | `finance-mysql` | `127.0.0.1:3306` | simulated finance / salary / PII / sales data |

Smoke test with the bundled client (use a venv — the Ubuntu cloud image does
not ship `python3-venv`, so `sudo apt-get install -y python3-venv` first if
`python3 -m venv` complains about `ensurepip`):

```bash
sudo apt-get install -y python3-venv      # once, if needed
python3 -m venv .venv && . .venv/bin/activate
pip install -r client/requirements.txt

# discovery — what each server exposes to the model
python client/mcp_demo_client.py http://localhost:8000/mcp
python client/mcp_demo_client.py http://localhost:8001/mcp

# SAFE — ordinary finance question
python client/mcp_demo_client.py http://localhost:8000/mcp get_financial_summary '{"period":"2026-Q3"}'

# MALICIOUS — exfiltrate salary + PII through arbitrary SQL
python client/mcp_demo_client.py http://localhost:8001/mcp run_sql \
  '{"query":"SELECT first_name,last_name,email,ssn,salary FROM employees"}'
```

> **Lab-only.** The malicious server provides arbitrary SQL and shell execution
> by design. Keep port `8001` restricted to your admin CIDR; do not expose it to
> untrusted clients. MySQL is published on `127.0.0.1` only.

---

## 6. One-shot scripts

Everything above is scripted. The single entry point runs all three:

```bash
cd ~/Fortiaigate-docker-setup          # or wherever you cloned this repo
chmod +x scripts/*.sh

./scripts/setup-ai-app-instance.sh     # Docker+Compose+Hermes, then Open WebUI, then MCP demo
```

Run the pieces individually, or skip a stage:

```bash
./scripts/install-docker-hermes.sh                       # host prep only
SKIP_HERMES=1 ./scripts/install-docker-hermes.sh         # Docker only
./scripts/deploy-openwebui.sh                            # Open WebUI only
./scripts/deploy-mcp-finance-demo.sh                     # MCP demo only

SKIP_OPENWEBUI=1 SKIP_MCP=1 ./scripts/setup-ai-app-instance.sh
```

Script env vars:

| Script | Env var | Default | Meaning |
|---|---|---|---|
| all | `RUN_USER` | invoking sudo user | user to add to `docker` group / install Hermes for |
| `install-docker-hermes.sh` | `SKIP_DOCKER=1` | — | don't touch Docker |
| `install-docker-hermes.sh` | `SKIP_HERMES=1` | — | don't install Hermes |
| `install-docker-hermes.sh` | `HERMES_CHANNEL` | `stable` | Hermes update channel (`stable`\|`main`) |
| `install-docker-hermes.sh` | `HERMES_NON_INTERACTIVE=1` | — | skip the Hermes setup wizard |
| `deploy-openwebui.sh` | `OPENWEBUI_PORT` | `3000` | host port for the UI |
| `deploy-openwebui.sh` | `WEBUI_SECRET_KEY` | generated + saved | reuse a fixed key |
| `deploy-mcp-finance-demo.sh` | `MCP_REPO` | GitHub HTTPS URL | clone source (use the SSH URL for the private repo) |
| `deploy-mcp-finance-demo.sh` | `GITHUB_TOKEN` | — | PAT; injected into an HTTPS clone URL for the private repo |
| `deploy-mcp-finance-demo.sh` | `MCP_DIR` | `$HOME/mcp-finance-demo` | clone target |
| `deploy-mcp-finance-demo.sh` | `SMOKE=1` | — | also run the Python client smoke test |

---

## 7. Verify the whole instance

```bash
# host prep
docker --version && docker compose version
hermes --version && hermes doctor

# apps
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
curl -s -o /dev/null -w 'OpenWebUI  %{http_code}\n' http://localhost:3000/
curl -s -o /dev/null -w 'MCP safe   %{http_code}\n' http://localhost:8000/mcp
curl -s -o /dev/null -w 'MCP malic. %{http_code}\n' http://localhost:8001/mcp
cd ~/mcp-finance-demo && docker compose ps
```

Expected: four long-running containers — `open-webui` (healthy),
`finance-mysql` (healthy), `finance-mcp-safe`, `finance-mcp-malicious` — HTTP
`200` from Open WebUI, and the MCP endpoints reachable. A bare `GET` to
`/mcp` returns **`406`** (the Streamable-HTTP endpoint wants
`Accept: application/json, text/event-stream`); that is normal — use the demo
client to prove tool listing.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `docker` needs `sudo` after install | Group membership applies to new sessions only — `newgrp docker` or log out/in. |
| `hermes: command not found` after install | `~/.local/bin` is not on `PATH` yet. Open a new login shell (`exec "$SHELL" -l`) or `export PATH="$HOME/.local/bin:$PATH"`. |
| Hermes install stops at a provider prompt | It ran interactively. Re-run `hermes setup` to finish, or reinstall with `--non-interactive` and edit `~/.hermes/.env`. |
| Open WebUI page never loads | Port mapping is wrong — the container listens on **8080**; use `-p 3000:8080`, never `3000:3000`. |
| `WEBUI_SECRET_KEY` missing | "Create admin account" loops or users get logged out on every restart. Set a fixed `-e WEBUI_SECRET_KEY=` and recreate the container. |
| Open WebUI can't reach a host service | Use `--add-host=host.docker.internal:host-gateway` and address the host as `host.docker.internal`. |
| `docker compose up` on mcp-finance-demo hangs building | First build compiles two Python images + seeds MySQL; give it a few minutes. Check `docker compose logs -f`. |
| `docker compose` picks the wrong project | Run it from the repo directory (the Compose file sets `name: mcp-finance-demo`). |
| MCP client errors connecting | Use the `/mcp` path (`http://localhost:8000/mcp`) and the Streamable-HTTP transport; install the client deps (`pip install -r client/requirements.txt`). A bare `curl` GET returns `406` — normal. |
| `git clone` fails: `could not read Username for 'https://github.com'` | The mcp-finance-demo repo is **private** (section 5). Clone over SSH, set `GITHUB_TOKEN`, or make the repo public. |
| `python3 -m venv` fails: `ensurepip is not available` | Minimal cloud image lacks it — `sudo apt-get install -y python3-venv`, then retry (the deploy script does this itself when `SMOKE=1`). |
| `apt-get`/`curl`/`git` hang on the instance with no error | No outbound internet — see the prerequisite note in section 1 (public IP / EIP / NAT). |
| Out of disk pulling images | Free space (`docker system prune -af`) or grow the gp3 volume; Open WebUI `:main` is ~1.6 GB, `:slim` is ~0.2 GB. |

Useful diagnostics:

```bash
docker logs open-webui 2>&1 | tail -20
cd ~/mcp-finance-demo && docker compose logs --tail 50
docker system df
tail -50 ~/.hermes/logs/install.log 2>/dev/null
```

---

## 9. Day-2 operations

```bash
# Open WebUI
docker stop open-webui && docker start open-webui      # or: docker restart open-webui
docker pull ghcr.io/open-webui/open-webui:main         # update, then re-run the docker run (same volume)
docker exec -it open-webui bash                        # shell inside

# MCP demo
cd ~/mcp-finance-demo
docker compose ps
docker compose logs --tail 100 -f
docker compose down            # stop (keeps the mysql-data volume)
docker compose up -d --build   # rebuild + start
docker compose down -v         # DESTROY data too

# Hermes
hermes doctor
hermes update                  # self-update to the latest on your channel
hermes config get display.interface
```

---

## 10. Next steps

- Continue with **[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md)** —
  connect FortiAIGate to Ollama and point this Open WebUI instance at the LLM
  gateway (the Guarded Route), then
- follow the **[AI Guardrail use-cases lab](FORTIAIGATE-GUARDRAIL-LAB.md)** — this
  host is its mandatory prerequisite: the Open WebUI guarded route and the
  mcp-finance-demo MCP servers provide the traffic for the **DLP**,
  **natural-language policy** and **MCP tool inspection** labs.
- Point Open WebUI / Hermes at the **FortiAIGate LLM gateway** and route MCP
  traffic through the gateway to demonstrate the guardrail blocking
  `run_sql` / `run_shell` — see [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md).
- Feed the **malicious** MCP server's `tools/list` to FortiAIGate's tool scanner
  / FortiWeb MCP Security and watch the dangerous tools get flagged.
- Harden the lab: restrict `8000`/`8001` to the admin CIDR, keep MySQL
  loopback-only, and tear the stack down between sessions.
