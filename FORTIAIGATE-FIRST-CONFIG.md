# FortiAIGate First-Time Configuration

**Step 4** of the workshop sequence: configure a freshly deployed **FortiAIGate
8.0.2** for the first time — create the Super Admin account and the
organization, then import the licence.

This guide is the **first** of the two configuration guides:

1. **FortiAIGate First-Time Configuration** (this file) — admin + organization
   setup, licence import.
2. **[Connecting LLMs and AI Applications](FORTIAIGATE-CONNECT-LLM.md)** —
   model provider, workspace, virtual keys, verification.

> Everything here is done in the **Organization** portal of the FortiAIGate WebUI
> (`https://fortiaigate<id>.fortiseahk.com/ui`).

---

## 1. Initial setup

On a fresh deployment, the login page redirects to the **Set up FortiAIGate**
wizard, which creates the first Super Admin account and the organization. The
wizard can only be run once.

1. In the **Super administrator** step, enter:
   - **Email:** `admin@fortinet.demo`
   - **Display name:** `Admin` (optional)
   - **Password** and **Confirm password:** `<password>`
2. Click **Next**.
3. In the **Organization** step, enter:
   - **Organization name:** `Fortinet Demo`
   - **External URL:** `https://fortiaigate<id>.fortiseahk.com` (do not add `/ui`
     or any other path). This is the address used in invitation and SSO links; it
     does not change how the labs reach FortiAIGate.
4. Click **Finish setup**. FortiAIGate signs you in automatically and redirects
   you to the **License** page, where you continue with the next step.

From now on, sign in with `<Admin email>` / `<admin password>`.

---

## 2. Licenses (please contact the instructor)

The licence will be installed by the instructor.

The step by step:

1. On the **License** page, where you were redirected after the initial setup,
   click **Upload Licenses**.
2. In the **Upload GPU Licenses** dialog, click **Choose License Files** and
   select the licence files (`.lic`) provided for your lab.
3. Click **Upload Licenses**.
4. Review the licence status and check that **Security Scanning** is enabled.
   Without it, FortiAIGate forwards the traffic but does not inspect it.

Once the licences are uploaded, the full menu becomes available.

FortiAIGate has three portals, selected from the dropdown menu in the upper left
corner: **Organization**, **Workspace**, and **Home**. All the next steps in this
lab are done in the **Organization** portal.

---

## Next step

With the organization created and the licence imported, continue with the
application host and then the second configuration guide:

1. **[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)** — install and configure the AI
   application host (Hermes Agent, Docker, **Open WebUI**, and the
   **mcp-finance-demo** MCP servers).
2. **[FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md)** — connect
   FortiAIGate to Ollama and to the AI applications (model provider, workspace,
   virtual keys, verification).

---

## Where this sits in the sequence

| # | Document | Purpose |
|---|---|---|
| **1** | [PREPARATION.md](PREPARATION.md) | Day-before prep: AWS account, VPC, EC2 instances, download the FortiAIGate images, then stop the instances |
| **2** | [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) | On the GPU host: install Docker Engine + Compose + the NVIDIA driver + Container Toolkit |
| **3** | [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | Deploy FortiAIGate 8.0.2 with Fortinet's `deploy-docker-compose.sh` CLI |
| **4** | **FORTIAIGATE-FIRST-CONFIG.md** (this file) | First-time configuration: Super Admin + organization setup, licence import |
| **5** | [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) | AI application host: Hermes, Open WebUI, mcp-finance-demo MCP servers |
| **6** | [FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) | Connecting LLMs and AI applications: model provider, workspace, virtual keys, verification |
| **7** | [FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md) | AI Guardrail use cases: Data Loss Prevention (DLP), policy based on natural language, MCP tool inspection |
