# FortiAIGate 8.0.2 Hands-On Lab Guide

Hands-on lab guide for configuring a freshly deployed **FortiAIGate 8.0.2** and
connecting it to your LLM and AI applications. This is **step 4** of the workshop
sequence: after the day-before **[PREPARATION.md](PREPARATION.md)**, the
**[Docker + NVIDIA GPU guide](README.md)** and
**[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md)**, FortiAIGate is running but
still needs to be configured and connected.

The guide has **two parts**:

- **Part 1 — First-time configuration:** the initial administrator/organization
  setup and the licence import.
- **Part 2 — Connecting LLMs and AI applications:** the model provider, the
  workspace, the virtual keys, and the end-to-end verification.

> Everything in this guide is done in the **Organization** portal of the
> FortiAIGate WebUI (`https://fortiaigate<id>.fortiseahk.com/ui`).

---

## Part 1 — First-time configuration

### 1.1 Initial setup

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

### 1.2 Licenses (please contact the instructor)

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

## Part 2 — Connecting LLMs and AI applications

Now that FortiAIGate is installed, the next step is to create the basic
configuration required to integrate FortiAIGate with our LLM server, **Ollama**.
This server is used by the **OWASP server** (our AI Agent app) to exchange prompts
and progress with the various **OWASP LLM Top 10** labs available on the server.

The Open WebUI AI agent uses two paths to send prompts to the Ollama LLM,
**Direct Routing** and **Guarded Routing**, by which the prompts pass through
FortiAIGate.

FortiAIGate 8.0.2 is configured in the following order:

- **Model provider:** the connection from FortiAIGate to the LLM server (Ollama),
  with its credential and the models that can be used.
- **Workspace:** the team boundary that receives the models and credentials
  allocated by the organization.
- **Virtual key:** the credential that the application (the OWASP server) uses to
  authenticate to FortiAIGate. The application never needs the Ollama credential.
- **Detectors, guardrails, and policies:** the security inspection. We will
  configure them in each lab.

### 2.1 Model provider

Ollama is a self-hosted LLM server with an OpenAI-compatible API, so it is added
as a **Custom (self-hosted)** provider.

1. Go to **Models** (under **LLM Gateway**). The **AI Providers** tab is displayed
   by default.
2. Click **Add Provider** and select **Custom (self-hosted)**.
3. Configure the provider:
   - **Provider name:** `Ollama`
   - **Provider slug:** `faig-ollama`. The slug is the prefix of the public model
     names and cannot be changed after saving.
   - **Base URL:** `http://ollama.fortiseahk.com:11434/v1`
   - **API Format:** `OpenAI-compatible`
4. Click **Add Credential** and configure:
   - **Credential name:** `ollama-key`
   - **API key:** `ollama`
   - **Weight:** `1`
5. Click **Add Credential** to save the credential.
6. Under **Model Catalog**, add the models used by the labs.

Custom providers have no predefined catalog, so each model is added explicitly.
The public model name is the part of the Ollama model name before the `:`, and
the **Model ID** is the full Ollama model name:

| Public model name | Model ID |
|---|---|
| `llama3.2` | `llama3.2:3b` |
| `qwen2.5-coder` | `qwen2.5-coder:1.5b` |
| `qwen3` | `qwen3:4b-instruct` |

7. For each model set **Input Cost:** `0.75`, **Output Cost:** `4.5`.
8. Click **Test Connectivity** and check the result for the credential. A
   *skipped* result does not confirm connectivity.
9. Click **Add Integration** to save.
10. Select the **Models** tab and check the **Public Model Name** of each model
    exactly as displayed (it can include the `ollama` provider prefix). These are
    the model names that the application must use.
11. Select model one by one and click **Run Health Check** to check health. Do not
    run all at once.

### 2.2 Workspace

1. Go to **Workspaces** and click **Create Workspace**.
2. Configure the workspace:
   - **Name:** `Secure-AI`
   - **Admin(s):** `admin@fortinet.demo`
   - **Model access:** Grant model access **Ollama All Models** (added earlier).
   - **Credentials Setup:** allocate `faig-ollama-key` and check "set default".
   - **Workspace Budget:** Unlimited budget
   - **Requests Per Minute (RPM)** and **Tokens Per Minute (TPM):** leave empty.
   - **Policies:** none for now.
3. Click **Create workspace** and reopen it to verify the models, credential, and
   administrator.

### 2.3 Virtual key

#### 2.3.1 OWASP vkey

1. Go to **Virtual Keys** (under **LLM Gateway**) and click **Create Virtual
   Key**.
2. Configure the key:
   - **Scope:** `Workspace`
   - **Select Workspace:** `Secure-AI`
   - **Key Type:** `Service`
   - **Key name:** `owasp-app`
   - **Model Access:** click **Grant model access** and select the Ollama models.
   - **Bound credentials:** check that `faig-ollama/ollama-key` is bound.
   - **Budget, RPM, TPM, policies, and expiry:** leave the defaults.
3. Click **Create Virtual Key**.
4. Copy the displayed secret and store it, for example in a text file on the
   Client. The secret is shown only once; later views are masked.

#### 2.3.2 Open WebUI vkey

1. Go to **Virtual Keys** (under **LLM Gateway**) and click **Create Virtual
   Key**.
2. Configure the key:
   - **Scope:** `Workspace`
   - **Select Workspace:** `Secure-AI`
   - **Key Type:** `Service`
   - **Key name:** `openwebui-app`
   - **Model Access:** click **Grant model access** and select only the Ollama
     `faig-ollama-llama3.2:3b` model.
   - **Bound credentials:** check that `faig-ollama/ollama-key` is bound.
   - **Budget, RPM, TPM, policies, and expiry:** leave the defaults.
3. Click **Create Virtual Key**.
4. Copy the displayed secret and store it, for example in a text file on the
   Client. The secret is shown only once; later views are masked.

For now we don't enable any security feature.

### 2.4 Verification

From the Client, send a test request with the virtual key and the public model
name. Use a chat model such as `qwen3`. Replace `<virtual-key>` and
`<public-model-name>` with your values:

```bash
curl -k --request POST 'https://fortiaigate<id>.fortiseahk.com/ai/openai/v1/chat/completions' \
  --header 'Authorization: Bearer <virtual-key>' \
  --header 'Content-Type: application/json' \
  --data '{
    "model": "<public-model-name>",
    "messages": [{"role": "user", "content": "Reply with OK."}],
    "max_tokens": 16,
    "stream": false
  }'
```

1. Confirm that you get a model response.
2. Go to **Logs** (**Traffic Log** is displayed by default) and open the record of
   the request.
3. Check the virtual key `owasp-app`, the workspace `Secure-AI`, and the model.

The values that the OWASP server needs to use FortiAIGate are:

- **FortiAIGate endpoint:** `https://fortiaigate<id>.fortiseahk.com/ai/openai`
- **Virtual key:** the `owasp-app` secret
- **Model:** the public model name

This is all the basic configuration needed to start with the **OWASP Top 10 LLM
labs**.

Continue with the **LLM Protection (OWASP Top 10)** lab section and enjoy.

---

## Where this sits in the sequence

| # | Document | Purpose |
|---|---|---|
| **1** | [PREPARATION.md](PREPARATION.md) | Day-before prep: AWS account, VPC, EC2 instances, download the FortiAIGate images, then stop the instances |
| **2** | [README.md](README.md) | On the GPU host: install Docker Engine + Compose + the NVIDIA driver + Container Toolkit |
| **3** | [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | Deploy FortiAIGate 8.0.2 with Fortinet's `deploy-docker-compose.sh` CLI |
| **4** | **FORTIAIGATE-LAB-GUIDE.md** (this file) | First-time configuration, then connect LLMs and AI applications (model provider, workspace, virtual keys, verification) |
| **5** | [FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md) | AI Guardrail use cases: Data Loss Prevention (DLP), policy based on natural language, MCP tool inspection |
| — | [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) | Optional application host (Hermes, Open WebUI, mcp-finance-demo) — also a **prerequisite for the guardrail lab** |

The **Detectors, guardrails, and policies** are built in the
**[AI Guardrail use-cases lab](FORTIAIGATE-GUARDRAIL-LAB.md)** that follows this
guide (it requires [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) to be installed and
configured first).
