# Connecting LLMs and AI Applications

**Step 6** of the workshop sequence. Now that FortiAIGate is deployed and
configured for the first time
([FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md)) and the AI
application host is installed
([AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)), create the basic configuration
required to integrate FortiAIGate with our LLM server, **Ollama**, and to point
the AI applications at the gateway.

This server is used by the **OWASP server** (our AI Agent app) to exchange
prompts and progress with the various **OWASP LLM Top 10** labs available on the
server.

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

> Everything here is done in the **Organization** portal of the FortiAIGate WebUI
> (`https://fortiaigate<id>.fortiseahk.com/ui`), except the last step which is
> done in **Open WebUI** on the application host.

---

## 1. Model provider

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

---

## 2. Workspace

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

---

## 3. Virtual key

### 3.1 OWASP vkey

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

### 3.2 Open WebUI vkey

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

---

## 4. Point the AI applications at FortiAIGate

The AI application host is already installed
([AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)). Now give it the FortiAIGate
connection so its requests take the **Guarded Route**.

### 4.1 Open WebUI (Guarded Route)

1. On the application host, open **Open WebUI** (`http://<AI-APP-IP>:3000`).
2. Go to **Admin Panel → Settings → Connections**.
3. Add an OpenAI-compatible connection:
   - **API base URL:** `https://fortiaigate<id>.fortiseahk.com/ai/openai/v1`
   - **API key:** the **`openwebui-app`** virtual key secret from §3.2.
   - Accept the self-signed certificate if prompted.
4. Click the **refresh** icon next to the connection. A green **"Server
   connection verified"** pop-up confirms it.
5. The **Guarded Route** model (e.g. `faig-ollama-llama3.2-3b`) now appears in the
   chat model picker, alongside the Direct Route models read straight from Ollama.

> The Direct Route bypasses FortiAIGate; the Guarded Route passes through it. The
> guardrail lab uses the Guarded Route model.

### 4.2 Hermes / OWASP app (optional)

Any other client — Hermes, or the OWASP/PromptMe app — uses the same values:

- **FortiAIGate endpoint:** `https://fortiaigate<id>.fortiseahk.com/ai/openai`
- **Virtual key:** the `owasp-app` secret (§3.1)
- **Model:** the public model name

---

## 5. Verification

From the client, send a test request with the virtual key and the public model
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

---

## Next step

The **Detectors, guardrails, and policies** are built in the
**[AI Guardrail use-cases lab](FORTIAIGATE-GUARDRAIL-LAB.md)** that follows this
guide (it requires the application host
[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) to be installed and configured first).

---

## Where this sits in the sequence

| # | Document | Purpose |
|---|---|---|
| **1** | [PREPARATION.md](PREPARATION.md) | Day-before prep: AWS account, VPC, EC2 instances, download the FortiAIGate images, then stop the instances |
| **2** | [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) | On the GPU host: install Docker Engine + Compose + the NVIDIA driver + Container Toolkit |
| **3** | [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | Deploy FortiAIGate 8.0.2 with Fortinet's `deploy-docker-compose.sh` CLI |
| **4** | [FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md) | First-time configuration: Super Admin + organization setup, licence import |
| **5** | [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) | AI application host: Hermes, Open WebUI, mcp-finance-demo MCP servers |
| **6** | **FORTIAIGATE-CONNECT-LLM.md** (this file) | Connecting LLMs and AI applications: model provider, workspace, virtual keys, verification |
| **7** | [FORTIAIGATE-GUARDRAIL-LAB.md](FORTIAIGATE-GUARDRAIL-LAB.md) | AI Guardrail use cases: Data Loss Prevention (DLP), policy based on natural language, MCP tool inspection |
