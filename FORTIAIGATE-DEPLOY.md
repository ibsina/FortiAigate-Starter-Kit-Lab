# Deploying FortiAIGate on Ubuntu with Docker Compose

Guide to installing **FortiAIGate 8.0.2-build0055** on a single Ubuntu 22.04 host
using Fortinet's own `deploy-docker-compose.sh` CLI (the *FortiAIGate Docker
Compose CLI*). This is **step 3** of the workshop sequence: first do the
day-before **[PREPARATION.md](PREPARATION.md)** (AWS lab: VPC, EC2 instances,
image download) and the **[Docker + NVIDIA GPU guide](DOCKER-NVIDIA-GPU.md)** (host
prerequisites); then come here.

Verified end-to-end on an AWS **g6e.2xlarge** (NVIDIA **L40S**, 46 GB) running
Ubuntu 22.04.5 LTS with Docker 29.10.2, Compose v5.8.1 and NVIDIA driver
620.73.04 — the exact host built by the [main guide](DOCKER-NVIDIA-GPU.md).

---

## 1. What you get

One Compose project (`fortiaigate`) that brings up 13 long-running containers
plus 3 one-shot helper containers:

| Container | Role |
|---|---|
| `faig-nginx` | Edge proxy — terminates TLS on `:443`, routes `/ui`, `/api`, `/ai` |
| `faig-webui` | FortiAIGate web UI (Next.js, port 3000, behind nginx) |
| `faig-api` | Control-plane API (port 8000, behind nginx) |
| `faig-llm-gateway` | AI gateway that fronts your upstream LLMs (port 8080) |
| `faig-guardrail` | Guardrail engine (gRPC 50051 / health 50052) |
| `faig-policy-guard` | Policy model enforcement (vLLM-backed) |
| `faig-dlp-scanner` | Sensitive-data / DLP scanning |
| `faig-license-manager` | Licence validation against FortiCare |
| `faig-logd` | Syslog / logging service |
| `faig-triton` | NVIDIA Triton — serves the sensitive-data detection models |
| `faig-vllm-server` | vLLM — serves the policy model |
| `faig-postgres` | PostgreSQL 17 (Bitnami) |
| `faig-redis` | Redis 8 (Bitnami) |
| `fortiaigate-triton-model-loader-1` | one-shot: seeds Triton's model repo (`Exited (0)` is normal) |
| `fortiaigate-vllm-model-loader-1` | one-shot: seeds vLLM's model repo (`Exited (0)` is normal) |
| `fortiaigate-logd-api-ready-1` | one-shot: waits for API startup before LogD (`Exited (0)` is normal) |

Default layout after the wizard (all paths below are real, verified):

```
~/faig0055/                                     # release archives + CLI (your choice of dir)
├── FAIG_*.tar                                  # 12 image archives
├── deploy-docker-compose.sh                    # the CLI (interactive)
├── USER-GUIDE.md                               # Fortinet's reference
└── faig_deployment_assistant_data/             # state root
    ├── audit.log                               # every action with result=ok/pending
    ├── .lock
    ├── backups/
    ├── exports/fortiaigate-recovery-<ts>.tar.gz
    └── deployment/                             # the Compose project
        ├── .env                                # settings incl. secrets + GPU UUID pin
        ├── .faig-deploy.meta
        ├── docker-compose.yml
        ├── compose.sh                          # manual wrapper (always use this)
        ├── README.md                           # generated ops guide
        ├── nginx/nginx.conf
        ├── web_certs/tls.crt, tls.key
        └── licenses/cluster-id.pem             # cluster identity for licensing
```

---

## 2. Prerequisites

1. Finish the [Docker + NVIDIA GPU guide](DOCKER-NVIDIA-GPU.md) — Docker Engine, the
   Compose plugin, the NVIDIA driver and the Container Toolkit must all be in
   place. The CLI's preflight checks for exactly these.
2. Place the Fortinet release bundle somewhere on the host. It contains the
   `FAIG_*.tar` image archives, `deploy-docker-compose.sh` and `USER-GUIDE.md`.
   This guide uses `/home/ubuntu/faig0055`; use any **absolute** path.
3. **Untar the CLI archive in that folder.** The `FAIG_*.tar` *image* archives
   are loaded by the wizard as-is — leave them alone. Only the CLI bundle has to
   be unpacked: `FAIG_deploy-docker-compose-cli-V8.0.2-build0055-FORTINET.tar`
   contains exactly two top-level files, `deploy-docker-compose.sh` and
   `USER-GUIDE.md`.

   ```bash
   cd /home/ubuntu/faig0055
   tar -xf FAIG_deploy-docker-compose-cli-V8.0.2-build0055-FORTINET.tar
   chmod +x deploy-docker-compose.sh    # the archive does not carry the exec bit
   ls -lh deploy-docker-compose.sh USER-GUIDE.md
   ```

   You should now have the 12 `FAIG_*.tar` archives, `SHA256SUMS`,
   `deploy-docker-compose.sh` and `USER-GUIDE.md` side by side in
   `/home/ubuntu/faig0055` (the layout in section 1). Running `tar -xf` again is
   harmless — it just overwrites the two files.
4. Outbound internet is needed: the CLI pulls `bitnamilegacy/postgresql`,
   `bitnamilegacy/redis` and `nginx:1.27-alpine` from Docker Hub, and
   `faig-license-manager` reaches `fds1.fortinet.com:443` for FortiCare.
5. Ports **443** (HTTPS) and **8081** (HTTP redirect, loopback-only by default)
   must be free.

Recommended sizing: the wizard's own preflight wants **64 GB RAM** for Triton +
vLLM. 61 GB on a g6e.2xlarge raises a warning but works.

---

## 3. Run the wizard

```bash
cd ~/faig0055
chmod +x deploy-docker-compose.sh
./deploy-docker-compose.sh
```

### 3.1 Preflight

The CLI runs a read-only preflight first and prints `PASS`/`WARN`/`FAIL` lines:

```
INFO  OS: Ubuntu 22.04.5 LTS
PASS  Docker command is installed
PASS  Docker daemon is reachable (docker)
PASS  Docker Compose 5.8.1 (minimum 2.23.1)
PASS  CPU: 8 cores
WARN  RAM: 61 GB; 64+ recommended for Triton and vLLM
PASS  Docker disk: 194 GB free at /var/lib/docker
PASS  State disk: 194 GB free
PASS  GPUs:
      0, NVIDIA L40S, GPU-784479c7-..., 46068
PASS  NVIDIA container runtime is registered
PASS  FortiCare fds1.fortinet.com:443 is reachable
PASS  Docker Hub is reachable
Preflight result: 0 failure(s), 1 warning(s).
```

A `FAIL` here means fix the host before continuing (see the
[main guide's troubleshooting](DOCKER-NVIDIA-GPU.md#8-troubleshooting)); a `WARN` is
informational.

### 3.2 Wizard answers

On a fresh host the CLI detects no `.env` and starts the setup wizard. Answers
that produce the verified working deployment:

| Prompt | Answer |
|---|---|
| Where are the FortiAIGate images? | `1` — *Release archive folder on this server* |
| Absolute folder containing release image archives | the **absolute** path, e.g. `/home/ubuntu/faig0055` |
| Release images found in `<dir>` | `1` — `8.0.2-build0055` (12 archive files) |
| HTTPS port | `443` |
| HTTP redirect port | `8081` |
| Bind HTTP redirect to 127.0.0.1 only | `1` — Yes |
| Enable GPU content inspection | `1` — Yes |
| Detected GPUs | `1` — the listed GPU |
| **GPU numbers, comma separated** | **`1`** — see the warning below |
| LLM gateway memory in GB (minimum 2) | `8` |
| Log retention storage budget in GB (minimum 8) | `16` |
| Deployment namespace | `fortiaigate` |
| Use a FortiCare proxy | `2` — No |

> **The GPU prompt is the one that bites.** The prompt reads
> `GPU numbers, comma separated []:` and its default is **empty**. Pressing
> Enter keeps an empty/stale selection and the GPU binding is wrong. Always
> type `1` (the index of the detected GPU).

Pressing Enter on the other prompts accepts the bracketed default shown.

### 3.3 What the wizard writes

It saves the configuration and prints a *Deployment configuration summary* plus
a *Single deployment files* list — every entry should read `[ready]`:

```
[ready]   settings (contains secrets)    .../deployment/.env
[ready]   deployment metadata            .../deployment/.faig-deploy.meta
[ready]   Compose file                   .../deployment/docker-compose.yml
[ready]   manual Compose wrapper         .../deployment/compose.sh
[ready]   manual operations guide        .../deployment/README.md
[ready]   nginx configuration            .../deployment/nginx/nginx.conf
[ready]   TLS certificate                .../deployment/web_certs/tls.crt
[ready]   TLS private key                .../deployment/web_certs/tls.key
[ready]   cluster identity               .../deployment/licenses/cluster-id.pem
```

You land on the main menu:

```
  1. Review configuration and files
  2. Edit configuration, TLS, or recovery
  3. Deploy or reapply Docker Compose
  4. Inspect or control the deployment
  5. Images, backup, logs, and diagnostics
  6. Exit
```

The CLI is safe to re-run: configuration edits are saved immediately, so you
can exit and come back into the same menu without redoing the wizard.

---

## 4. Deploy

Choose `3` (*Deploy or reapply Docker Compose*).

On the first deployment the CLI asks for a **restricted recovery archive**:

```
A restricted recovery archive is required before the first deployment.
Create it now
  1. Yes
  2. No
Choice [1]:
```

Answer `1` — it writes
`faig_deployment_assistant_data/exports/fortiaigate-recovery-<timestamp>.tar.gz`
(identity, certificates, environment and metadata) so the deployment can be
recovered later.

It then shows the plan and asks for confirmation:

```
Plan: fresh nothing -> 8.0.2-build0055
  1. Verify normalized image set and image roles.
  2. Start the new stack with persistent volumes.
  3. Verify containers, edge routes, and guardrail readiness.
Type exactly APPLY to continue:
```

> **Type exactly `APPLY`.** Anything else (including a stray newline) aborts
> with `ERROR: apply confirmation did not match` and exits the CLI. Your
> configuration is already saved, so just re-enter the CLI at menu `3`.

What runs, in order (observed timings on a warm L40S host):

1. `docker load` + `docker tag` of the 12 archives — the Fortinet registry names
   (`dops-jfrog.fortinet-us.com/docker-fortiaigate-local/<image>:V8.0.2-build0055`)
   are normalised to local tags (`fortiaigate/<image>:8.0.2-build0055`). The two
   large archives (`faig-models`, `vllm-server`, ~30–40 GB) dominate this step
   (~15 min).
2. `docker compose --profile gpu up -d --remove-orphans` — pulls Postgres,
   Redis and nginx from Docker Hub, creates the volumes/network, then starts
   the stack. The one-shot model loaders copy the model repositories, Triton
   rebuilds its TensorRT engines, vLLM loads the policy model (~5–6 min on a
   warm host; longer the first time).
3. A readiness sweep over the edge routes and each service.

**Transient failures during the first sweep are normal.** While Triton and vLLM
are still coming up you will see lines like:

```
FAIL  faig-dlp-scanner     readiness 172.18.0.14:50052
FAIL  faig-vllm-server     HTTP 000000
FAIL  faig-vllm-server-meter HTTP 000000
INFO  Accelerator coverage snapshot is not available yet
```

They clear on their own once the model loaders finish. Re-run **menu 4 →
1 Status and health** after a few minutes rather than intervening.

At the end the CLI prints:

```
WARN: After completing first-run WebUI setup, run: .../deployment/compose.sh restart api
```

---

## 5. Verify

**Menu 4 → 1 (*Status and health*)** is the canonical check. A healthy stack:

```
PASS  /ui      HTTP 200
PASS  /api/    HTTP 404
PASS  /ai/     HTTP 403
PASS  faig-guardrail       readiness 172.18.0.3:50052
PASS  faig-policy-guard    readiness 172.18.0.5:50052
PASS  faig-llm-gateway     HTTP 200
PASS  faig-license-manager HTTP 200
PASS  faig-dlp-scanner     readiness 172.18.0.14:50052
PASS  faig-triton          HTTP 200
PASS  faig-triton-meter    HTTP 200
PASS  faig-vllm-server     HTTP 200
PASS  faig-vllm-server-meter HTTP 200
```

`/api/` returning **404** and `/ai/` returning **403** are both **expected**:
`/ai/` is the gateway endpoint and it refuses requests until a licence is
imported. Do not chase them.

Equivalent checks from the shell:

```bash
cd ~/faig0055/faig_deployment_assistant_data/deployment
./compose.sh ps -a                                  # 13 up, 3 x Exited (0)
curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1/ui     # 200
nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader   # ~39/46 GB
docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' faig-triton | grep NVIDIA_VISIBLE
nvidia-smi --query-gpu=uuid --format=csv,noheader    # must match the line above
```

The last two must agree — that is the GPU pin the CLI wrote into `.env`
(`FAIG_GPU_DEVICES`, `TRITON_DEVICE_0`, `VLLM_DEVICE_0`, plus the plural
`TRITON_DEVICES`/`VLLM_DEVICES`).

---

## 6. Complete first-run setup and install the licence

The stack runs unlicensed out of the box. Two steps finish the install, both in
the WebUI:

1. Open `https://<server-address>/ui` (accept the self-signed certificate unless
   you installed a trusted one). On a fresh stack `GET /api/v1/setup-status`
   returns `{"needs_setup":true}` — complete the first-run **administrator and
   organization setup**.
2. Get a licence from FortiCare using the cluster identity at
   `faig_deployment_assistant_data/deployment/licenses/cluster-id.pem`, then in
   the WebUI open **Licenses** and upload the `.lic` file. The licence is
   validated by the API and stored in PostgreSQL — no licence file is copied
   into or mounted by Compose.
3. Restart the API so the built-in detectors are seeded for the new
   organization:

```bash
cd ~/faig0055/faig_deployment_assistant_data/deployment
./compose.sh restart api
```

Before the licence is imported, `faig-license-manager` logs:

```
ERROR  NO USABLE LICENCE: ... valid_licences=0 cards=1 unreadable_sources=0
```

and the gateway refuses every request — that is the correct pre-licence state,
not a fault.

---

## 7. Day-2 operations

Always drive Compose through the generated wrapper — a bare `docker compose`
can pick a different project name and appear to lose data.

```bash
cd ~/faig0055/faig_deployment_assistant_data/deployment

./compose.sh ps -a                       # container status
./compose.sh logs --tail 200             # all logs
./compose.sh logs --tail 200 api logd    # selected services
./compose.sh config                      # render/validate the Compose file
./compose.sh up -d --remove-orphans      # apply changes
./compose.sh restart api                 # restart one service
./compose.sh stop                        # stop (keeps volumes)
```

The CLI itself (menu 4 *Inspect or control*, menu 5 *Images, backup, logs and
diagnostics*) wraps the same operations, plus backup and diagnostics.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `./deploy-docker-compose.sh: No such file or directory` / `Permission denied` | The CLI archive was never unpacked (or lost its exec bit). From `/home/ubuntu/faig0055`: `tar -xf FAIG_deploy-docker-compose-cli-V8.0.2-build0055-FORTINET.tar && chmod +x deploy-docker-compose.sh` — see section 2, step 3. |
| `ERROR: image folder must be absolute` at the archive-folder prompt | You typed `~/faig0055`. The prompt does not expand `~`; give the full path (`/home/ubuntu/faig0055`). |
| `ERROR: apply confirmation did not match` | You did not type exactly `APPLY` (a stray newline counts). Config is already saved — re-enter the CLI and pick menu `3` again. |
| `WARN RAM: 61 GB; 64+ recommended` | Informational. The stack runs; Triton + vLLM just have less headroom. |
| `FAIL faig-vllm-server HTTP 000000`, `FAIL faig-dlp-scanner readiness` during the first sweep | Transient — the model loaders are still seeding and vLLM is still loading. Re-check **menu 4 → 1** after a few minutes. |
| `fortiaigate-logd-api-ready-1` / `*-model-loader-1` show `Exited (0)` | Normal. These are one-shot helpers; `Exited (0)` is their success state. |
| `/api/` returns 404, `/ai/` returns 403 | Expected, including after a healthy deploy. `/ai/` refuses requests until a licence is imported. |
| `NO USABLE LICENCE` in `faig-license-manager` logs | No licence imported yet — upload the `.lic` on the WebUI **Licenses** page (section 6). |
| GPU containers exit `128` after the instance was stopped and started | Stopping a GPU instance can change the GPU UUID, and the deployment pins that UUID in `.env`. Re-select the GPU (menu 2 → wizard, answer `1` at the GPU prompt) or update `FAIG_GPU_DEVICES` / `TRITON_DEVICE_0` / `VLLM_DEVICE_0` (and the plural `*_DEVICES`) in `.env`, then reapply (menu 3). |
| UI shows "GPU not detected" **during** startup | Transient. The guardrail/licence manager build their GPU inventory by polling the engines' meter endpoints, which refuse connections until vLLM is healthy. If `nvidia-smi` and the `faig-triton` `NVIDIA_VISIBLE_DEVICES` value already match the `.env` pin, wait — do not restart anything. |
| Port 443 / 8081 already in use | Something else holds the port (the CLI preflight flags this). Stop the other listener or change the ports in the wizard (menu 2). |
| LogD reports no syslog device ID | LogD needs the same cluster identity and namespace as `license-manager`; those are mounted by the deployment. Restart it with `./compose.sh up -d logd` (avoid `--no-deps`, which skips the API startup check). |

Useful logs:

```bash
docker logs faig-license-manager 2>&1 | tail -5
docker logs faig-guardrail 2>&1 | tail -5
docker logs faig-api 2>&1 | tail -20
tail -20 ~/faig0055/faig_deployment_assistant_data/audit.log   # actions + result=ok
```

---

## 9. Reference

- The wizard's own menu map: `1` review · `2` edit config/TLS/recovery ·
  `3` deploy or reapply · `4` inspect/control · `5` images/backup/logs · `6` exit.
- Configuration submenu: `1` wizard · `2` regenerate files from `.env` ·
  `3` TLS · `4` export recovery · `5` back.
- The Compose file interpolates `${TRITON_DEVICE_0-}` / `${VLLM_DEVICE_0-}`, so
  editing `.env` is enough for a GPU re-pin — regeneration is only needed when
  other keys change.
- Fortinet's authoritative reference is `USER-GUIDE.md` in the release bundle.

---

## 10. Next step: configure FortiAIGate

With the stack deployed, continue with
**[FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md)** — **first-time
configuration** (Super Admin + organization setup, licence import). Then install
the application host ([AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)) and follow
**[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md)** to connect LLMs and
AI applications.
