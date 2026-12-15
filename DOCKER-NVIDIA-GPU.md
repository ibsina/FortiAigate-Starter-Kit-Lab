# Docker + Docker Compose + NVIDIA GPU on Ubuntu 22.04 (AWS EC2)

Step-by-step guide to turn a fresh Ubuntu 22.04 EC2 instance into a Docker host
with NVIDIA GPU passthrough into containers (`docker run --gpus all`).

Verified end-to-end on an AWS **g6e.2xlarge** (NVIDIA **L40S**, 46 GB) running
Ubuntu 22.04.5 LTS with the `6.8.0-1066-aws` kernel, including a reboot to prove
the setup survives a restart.

| Component | Version installed |
|---|---|
| Ubuntu | 22.04.5 LTS (jammy), kernel `6.8.0-1066-aws`, x86_64 |
| Docker Engine | `5:29.10.2-1~ubuntu.22.04~jammy` (docker-ce, official Docker repo) |
| Docker Compose | `v5.8.1` (docker-compose-plugin) |
| containerd.io | `2.4.3` |
| NVIDIA driver | `620.73.04` (`nvidia-driver-620-open`, DKMS) |
| NVIDIA Container Toolkit | `1.20.2` (libnvidia-container `1.20.2`) |
| CUDA (user-mode) | `13.5` |

> Run everything as a user with `sudo` (e.g. `ubuntu`). Commands are copy-paste
> ready for a clean install; re-running them is safe (idempotent).

---

## What's in this repo

The guides follow the workshop sequence — **prepare the lab**, then **install
the Docker + NVIDIA prerequisites**, then **deploy FortiAIgate**:

| Order | Document | Host | Covers |
|---|---|---|---|
| **1** | **[PREPARATION.md](PREPARATION.md)** | AWS console | **Day-before prep:** AWS account + GPU quota, VPC/public subnet, SSH key pair, security group, launch the **AI-Application** (`t3a.medium`) and **FortiAIgate** (`g6e.2xlarge`) EC2 instances, download the FortiAIgate 8.0.2 images, then **stop** both instances |
| **2** | **DOCKER-NVIDIA-GPU.md** (this file) | **GPU** host | Docker Engine + Compose + NVIDIA driver + Container Toolkit on a fresh Ubuntu 22.04 host, with GPU passthrough into containers |
| **3** | **[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md)** | **GPU** host | Deploying **FortiAIGate 8.0.2-build0055** with Fortinet's `deploy-docker-compose.sh` CLI — wizard answers, `APPLY`, verification, licence import, day-2 ops and troubleshooting |
| **4** | **[FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md)** | FortiAIGate **WebUI** | **First-time configuration:** Super Admin + organization setup and licence import |
| **5** | **[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)** | **application** host (no GPU) | The AI app host: **Hermes Agent** (native, not Docker), **Docker + Compose**, **Open WebUI** (Docker), and the **mcp-finance-demo** MCP servers |
| **6** | **[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md)** | FortiAIGate **WebUI** + AI app host | **Connecting LLMs and AI applications:** model provider, workspace, virtual keys, pointing Open WebUI at the gateway, verification |
| **7** | **[FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md)** | FortiAIGate **WebUI** + AI app host | **AI Guardrail use cases:** detectors/guardrails/policies for **Data Loss Prevention (DLP)**, **policy based on natural language**, and **MCP tool inspection** |

Scripts:

| Script | Runs |
|---|---|
| [`scripts/download-faig.sh`](scripts/download-faig.sh) | Downloads the FortiAIgate 8.0.2 image archives + SHA256SUMS into `~/faig0055` (run on the FortiAIgate GPU instance — see [PREPARATION.md](PREPARATION.md)) |
| [`scripts/install-docker-nvidia-gpu.sh`](scripts/install-docker-nvidia-gpu.sh) | One-shot installer for the GPU host guide (Docker + Compose + NVIDIA driver + Container Toolkit) |
| [`scripts/install-docker-hermes.sh`](scripts/install-docker-hermes.sh) | AI app host prep: Docker Engine + Compose + Hermes Agent (native) |
| [`scripts/deploy-openwebui.sh`](scripts/deploy-openwebui.sh) | Open WebUI container on `:3000` |
| [`scripts/deploy-mcp-finance-demo.sh`](scripts/deploy-mcp-finance-demo.sh) | Clone + run the mcp-finance-demo MCP stack on `:8000`/`:8001` |
| [`scripts/setup-ai-app-instance.sh`](scripts/setup-ai-app-instance.sh) | All three AI app host stages, in order |

**Workshop sequence:**
[PREPARATION.md](PREPARATION.md) (day-before AWS prep) → on the **GPU host:**
this file → [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) →
[FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md) (Super Admin +
organization setup, licence) → on the **application host:**
[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) → then
[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) (model provider,
workspace, virtual keys, verification) →
[FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md) (DLP,
natural-language policy, MCP tool inspection).

---

## 1. Prerequisites

```bash
sudo apt-get update -y
sudo apt-get install -y ca-certificates curl gnupg
```

Check whether Docker and/or an NVIDIA driver are already present:

```bash
which docker; docker --version            # Docker (optional at this point)
nvidia-smi                                # NVIDIA driver, if any
lspci | grep -i nvidia                    # confirm the GPU is visible to the OS
```

If `lspci` shows no NVIDIA device, the instance type has no GPU (or the GPU is
not attached) — stop here and fix the instance before continuing.

---

## 2. Install Docker Engine + Docker Compose

Install from Docker's official APT repository (not the `docker.io` snap/Ubuntu
package) so Compose v2 is available as `docker compose`.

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

# Enable the daemon at boot and start it now
sudo systemctl enable --now docker

# Run docker without sudo (re-login / newgrp to apply)
sudo usermod -aG docker "$USER"
```

Verify:

```bash
docker --version
docker compose version
systemctl is-enabled docker && systemctl is-active docker
docker run --rm hello-world
```

> If `docker run` still asks for sudo, the group change has not taken effect in
> your current session. Log out and back in, or run `newgrp docker`.

---

## 3. Install the NVIDIA driver

Pick the driver branch that matches your GPU/driver family. On Ubuntu the
`ubuntu-drivers` tool reports the recommended branch:

```bash
sudo apt-get install -y ubuntu-drivers-common
ubuntu-drivers devices            # look for "recommended"
```

Install the recommended driver together with the matching kernel headers so the
DKMS module builds against the running kernel:

```bash
sudo apt-get install -y linux-headers-$(uname -r) nvidia-driver-620-open
```

> - `-open` = NVIDIA open kernel modules (supported on Turing and newer, incl.
>   L40S / Ada). The proprietary module (`nvidia-driver-620`) works too; use
>   `-server`/`-server-open` on headless servers if you want the LTSB branch.
> - The kernel headers package **must** match the running kernel (`uname -r`),
>   otherwise DKMS cannot build `nvidia.ko`.

Confirm the module built and loads:

```bash
dkms status                       # -> nvidia/620.73.04, <kernel>, x86_64: installed
sudo modprobe nvidia              # load it now (a reboot also loads it)
nvidia-smi
```

`nvidia-smi` should print the GPU name, driver version and total memory. If it
says *"couldn't communicate with the NVIDIA driver"*, see Troubleshooting.

---

## 4. Install the NVIDIA Container Toolkit

This is what lets Docker expose the GPU to containers.

```bash
# Repository + key
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null

# Install
sudo apt-get update -y
sudo apt-get install -y nvidia-container-toolkit

# Register the nvidia runtime with Docker and restart the daemon
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

After this, `/etc/docker/daemon.json` contains an `nvidia` runtime and the CDI
spec is generated at `/var/run/cdi/nvidia.yaml`:

```json
{
    "runtimes": {
        "nvidia": {
            "args": [],
            "path": "nvidia-container-runtime"
        }
    }
}
```

---

## 5. Verify GPU passthrough

Host:

```bash
nvidia-smi
```

Container:

```bash
docker run --rm --gpus all nvidia/cuda:12.6.3-base-ubuntu22.04 nvidia-smi
```

Both must list the GPU. A successful run inside the container looks like:

```
GPU 0: NVIDIA L40S (UUID: GPU-784479c7-...)
```

You can also request a specific GPU count or device:

```bash
docker run --rm --gpus 1 ...                    # one GPU
docker run --rm --gpus '"device=0"' ...         # a specific device
```

In `docker compose`, add the reservation:

```yaml
services:
  app:
    image: nvidia/cuda:12.6.3-base-ubuntu22.04
    command: nvidia-smi
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all          # or: 1, or ["device=0"]
              capabilities: [gpu]
```

---

## 6. Make it survive a reboot

The NVIDIA modules normally autoload on GPU detection, but on some AMIs the
`nvidia_uvm` module (required for CUDA) is not loaded automatically. Make it
explicit:

```bash
printf "nvidia\nnvidia_uvm\nnvidia_modeset\nnvidia_drm\n" \
  | sudo tee /etc/modules-load.d/nvidia.conf

sudo systemctl enable nvidia-persistenced
```

Verify with an actual reboot (safe on an empty host):

```bash
sudo reboot
# after it comes back:
lsmod | grep nvidia
nvidia-smi
docker run --rm --gpus all nvidia/cuda:12.6.3-base-ubuntu22.04 nvidia-smi -L
```

---

## 7. One-shot install script

The whole procedure above is scripted in
[`scripts/install-docker-nvidia-gpu.sh`](scripts/install-docker-nvidia-gpu.sh):

```bash
chmod +x scripts/install-docker-nvidia-gpu.sh
./scripts/install-docker-nvidia-gpu.sh          # driver branch auto-detected
NVIDIA_DRIVER=nvidia-driver-620-open ./scripts/install-docker-nvidia-gpu.sh   # pin a branch
```

The script installs Docker + Compose, the NVIDIA driver + headers, the NVIDIA
Container Toolkit, configures boot persistence, restarts Docker and runs the
`--gpus all` smoke test.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `nvidia-smi` fails: *"couldn't communicate with the NVIDIA driver"* | Module not loaded/built. Run `sudo modprobe nvidia`; check `dkms status` shows `installed` for `uname -r`; reinstall with the matching `linux-headers-$(uname -r)`. |
| `dkms status` shows `built` but not `installed`, or build fails | Missing/mismatched kernel headers, or no compiler. `sudo apt-get install -y linux-headers-$(uname -r) build-essential` then `sudo dkms autoinstall`. |
| `docker: Error response ... could not select device driver "nvidia"` | Container Toolkit not installed or Docker not restarted. Re-run `sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker`. |
| `docker` needs `sudo` after adding the group | Group membership applies to new sessions only — `newgrp docker` or re-login. |
| GPU visible on host but not in container after reboot | Modules not autoloaded — add `/etc/modules-load.d/nvidia.conf` (section 6). |
| `nvidia-smi` inside container shows older driver than host | Container image ships its own userspace libs; make sure the image's CUDA/driver requirement is <= the host driver. |

Useful diagnostics:

```bash
sudo nvidia-ctk cdi list                       # CDI devices Docker can see
docker info | grep -i runtime                  # nvidia runtime registered?
cat /etc/docker/daemon.json
sudo journalctl -u docker -n 50 --no-pager
```

---

## 9. Notes for GPU-accelerated AI workloads

Once `--gpus all` works, GPU-backed workloads (LLM inference servers, FortiAIGate
/ AI-gateway containers, vector DBs, GPU-enabled compose stacks) can run on the
same host. Two practical notes:

- **Persistence mode** avoids the ~1-2 s driver re-init on each start:
  `sudo nvidia-smi -pm 1` (or rely on `nvidia-persistenced`, enabled above).
- **Compose stacks**: keep the `deploy.resources.reservations.devices` block
  above on the GPU service; non-GPU sidecars (proxies, DBs) need no changes.

---

## 10. Next step: deploy FortiAIGate

With Docker, Compose and GPU passthrough working, continue with
**[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md)** to bring up the FortiAIGate
stack (13 containers: nginx edge, web UI, API, LLM gateway, guardrail, Triton
and vLLM on the GPU, PostgreSQL and Redis) using Fortinet's
`deploy-docker-compose.sh` CLI.
