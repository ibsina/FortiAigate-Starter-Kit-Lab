# FortiAIgate Starter Kit Enablement Hands-on Lab Guide

Participant-facing guide set for the **FortiAIGate 8.0.2 Technical Enablement and
Hands-on Workshop**. The guides take you from a blank AWS account to a running
**FortiAIGate AI gateway** that fronts an LLM, serves AI applications, and applies
**AI guardrails** — then walks through the protected use cases.

---

## Objective

By the end of the workshop you will have:

- **Deployed FortiAIGate 8.0.2** on a GPU host (Docker Compose), licensed and
  verified.
- **Connected an LLM** (Ollama, OpenAI-compatible) as a model provider, with a
  workspace and virtual keys that separate the gateway from the apps.
- **Wired AI applications** (Open WebUI, an AI agent) to the gateway's **Guarded
  Route** instead of talking to the model directly.
- **Applied AI guardrails** to inspect prompts, responses, and MCP tool traffic:
  - **Data Loss Prevention (DLP)** — detect and redact sensitive data.
  - **Policy based on natural language** — describe prohibited behaviour in
    plain language and match it semantically.
  - **MCP tool inspection** — inspect tool definitions, tool calls and tool
    responses from MCP servers.
- **Gained visibility** into every request (usage, cost, and security events) in
  the FortiAIGate Traffic Log — the foundation for the OWASP LLM Top 10 lab
  exercises.

---

## Lab topology

Two EC2 instances in one VPC (AWS **ap-northeast-2**, Seoul):

```
   AI-Application host (t3a.medium, no GPU)          GPU host (g6e.2xlarge, NVIDIA L40S)
   ┌──────────────────────────────────┐              ┌──────────────────────────────────┐
   │  Open WebUI        (:3000)       │   LLM / MCP  │  FortiAIGate 8.0.2 (Docker)      │
   │  Hermes Agent      (native)      │ ───────────▶ │   LLM gateway · guardrails · DLP │
   │  mcp-finance-demo  (:8000/:8001) │              │   Triton · vLLM · Postgres · Redis│
   └──────────────────────────────────┘              └──────────────────────────────────┘
                                                              │  OpenAI-compatible
                                                              ▼
                                                     Ollama LLM server (:11434)
```

The applications reach the model **through FortiAIGate** (the Guarded Route), so
every prompt, response and tool call is inspected before it is delivered.

---

## Workshop flow

```
 Day before ──▶ GPU host ──────────────────────────────▶ Application host ──▶ Connect + Labs
  ①PREP          ②Docker/NVIDIA  ③DEPLOY  ④FIRST-CONFIG   ⑤AI-APP            ⑥CONNECT-LLM  ⑦GUARDRAIL-LAB
```

1. **Prepare** the lab the day before (AWS account, VPC, EC2 instances, download
   the FortiAIGate images, then **stop** the instances).
2. On the **GPU host**: install the **Docker + NVIDIA GPU** prerequisites, then
   **deploy FortiAIGate 8.0.2** and complete its **first-time configuration**.
3. On the **application host**: install **Hermes, Open WebUI and the
   mcp-finance-demo MCP servers**.
4. Back on the **GPU host**: **connect the LLM and AI applications** (model
   provider, workspace, virtual keys), then run the **AI Guardrail use-cases
   lab**.

Follow the documents in the numbered order below — each guide links to the next.

### Infrastructure as code (Terraform)

Step 1 (**PREPARATION.md**) and the host prerequisites from steps 2 and 5 can be
provisioned automatically with the template in **[`terraform/`](terraform/)**:
one `terraform apply` creates the VPC, public subnet, security group, SSH key
pair and both EC2 instances (with first-boot bootstrap of the GPU and application
hosts), and can stop them to save GPU cost. See
[`terraform/README.md`](terraform/README.md). The manual console walk-through in
[PREPARATION.md](PREPARATION.md) remains the reference.

---

## Documents

| Order | Document | Host | Covers |
|---|---|---|---|
| **1** | [PREPARATION.md](PREPARATION.md) | AWS console | **Day-before prep:** AWS account + GPU quota, VPC/public subnet, SSH key pair, security group, launch the **AI-Application** (`t3a.medium`) and **FortiAIGate** (`g6e.2xlarge`) EC2 instances, download the FortiAIGate 8.0.2 images, then **stop** both instances |
| **2** | [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) | **GPU** host | Docker Engine + Compose + NVIDIA driver + Container Toolkit on a fresh Ubuntu 22.04 host, with GPU passthrough into containers |
| **3** | [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | **GPU** host | Deploy **FortiAIGate 8.0.2-build0055** with Fortinet's `deploy-docker-compose.sh` CLI — wizard answers, `APPLY`, verification, licence import, day-2 ops and troubleshooting |
| **4** | [FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md) | FortiAIGate **WebUI** | **First-time configuration:** Super Admin + organization setup, licence import |
| **5** | [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) | **application** host | The AI app host: **Hermes Agent** (native, not Docker), **Docker + Compose**, **Open WebUI** (Docker), and the **mcp-finance-demo** MCP servers |
| **6** | [FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) | FortiAIGate **WebUI** + AI app host | **Connecting LLMs and AI applications:** model provider, workspace, virtual keys, pointing Open WebUI at the gateway, verification |
| **7** | [FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md) | FortiAIGate **WebUI** + AI app host | **AI Guardrail use cases:** detectors/guardrails/policies for **Data Loss Prevention (DLP)**, **policy based on natural language**, and **MCP tool inspection** |

---

## Repository layout

```
Fortiaigate-docker-setup/
├── README.md                     # this file — objective, topology, flow, index
├── PREPARATION.md                # 1  day-before AWS prep + image download
├── DOCKER-NVIDIA-GPU.md          # 2  Docker + NVIDIA GPU host prerequisites
├── FORTIAIGATE-DEPLOY.md         # 3  deploy FortiAIGate 8.0.2
├── FORTIAIGATE-FIRST-CONFIG.md   # 4  first-time configuration (admin, org, licence)
├── AI-APP-INSTANCE.md            # 5  AI application host (Hermes, Open WebUI, MCP)
├── FORTIAIGATE-CONNECT-LLM.md    # 6  connect LLMs + AI applications
├── FORTIAIGATE-GUARDRAIL-LAB.md  # 7  AI Guardrail use cases
├── scripts/
│   ├── download-faig.sh               # pull the FortiAIGate 8.0.2 images (GPU host)
│   ├── install-docker-nvidia-gpu.sh   # Docker + Compose + NVIDIA driver + toolkit
│   ├── install-docker-hermes.sh       # AI app host: Docker + Compose + Hermes (native)
│   ├── deploy-openwebui.sh            # Open WebUI container on :3000
│   ├── deploy-mcp-finance-demo.sh     # mcp-finance-demo MCP stack on :8000/:8001
│   └── setup-ai-app-instance.sh       # all three AI app host stages, in order
└── terraform/                    # infrastructure-as-code for PREPARATION.md
    ├── README.md                      # what it creates, prerequisites, usage
    ├── versions.tf                    # provider versions
    ├── variables.tf                   # region, admin_cidr, instance types, ...
    ├── main.tf                        # VPC, public subnet, IGW, route table, SG, key pair
    ├── instances.tf                   # AI-Application + FortiAIGate EC2, instance state
    ├── outputs.tf                     # IPs, SSH commands, WebUI URLs, stop command
    ├── terraform.tfvars.example       # copy to terraform.tfvars
    ├── iam/
    │   ├── terraform-runner-policy.json        # permissions for the Terraform runner
    │   └── terraform-runner-trust-policy.json  # EC2 trust policy
    └── user_data/
        ├── gpu_host.sh.tftpl          # GPU host bootstrap (Docker + NVIDIA)
        └── app_host.sh.tftpl          # app host bootstrap (Hermes + Open WebUI + MCP)
```

---

## Scripts

| Script | Runs on | Purpose |
|---|---|---|
| [`scripts/download-faig.sh`](scripts/download-faig.sh) | FortiAIGate GPU host | Download the FortiAIGate 8.0.2 image archives + `SHA256SUMS` into `~/faig0055` (see [PREPARATION.md](PREPARATION.md)) |
| [`scripts/install-docker-nvidia-gpu.sh`](scripts/install-docker-nvidia-gpu.sh) | GPU host | One-shot installer for the [Docker + NVIDIA GPU guide](DOCKER-NVIDIA-GPU.md) |
| [`scripts/install-docker-hermes.sh`](scripts/install-docker-hermes.sh) | AI app host | Docker Engine + Compose + Hermes Agent (native) |
| [`scripts/deploy-openwebui.sh`](scripts/deploy-openwebui.sh) | AI app host | Open WebUI container on `:3000` |
| [`scripts/deploy-mcp-finance-demo.sh`](scripts/deploy-mcp-finance-demo.sh) | AI app host | Clone + run the mcp-finance-demo MCP stack on `:8000`/`:8001` |
| [`scripts/setup-ai-app-instance.sh`](scripts/setup-ai-app-instance.sh) | AI app host | All three AI app host stages, in order |
