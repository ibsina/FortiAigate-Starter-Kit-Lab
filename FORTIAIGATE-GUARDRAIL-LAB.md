# FortiAIGate AI Guardrail Use Cases — Hands-On Lab

Step-by-step lab for the three core **FortiAIGate AI Guardrail** use cases:

1. **Data Loss Prevention (DLP)** — find and redact sensitive data.
2. **Policy based on Natural Language** — describe prohibited behaviour in plain
   language and let FortiAIGate match it semantically.
3. **MCP tool inspection** — inspect the tool definitions, tool calls and tool
   responses an AI agent exchanges with the model.

Every step is a real FortiAIGate 8.0.2 workflow: you build a **Detector**, wrap it
in a **Guardrail**, and apply it with a **Policy**. The labs are driven from the
**Open WebUI** guarded route and the **MCP** servers installed on the AI
application host.

> **Prerequisites — do these first, in order.** This lab assumes the full
> workshop chain is already done:
>
> 1. [PREPARATION.md](PREPARATION.md) — day-before AWS prep + image download.
> 2. [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) — Docker + NVIDIA GPU on the GPU host.
> 3. [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) — deploy FortiAIGate 8.0.2.
> 4. [FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md) — first-time
>    configuration (Super Admin + organization setup, licence import).
> 5. **[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)** — **mandatory for this lab.**
>    The AI application host must be installed and configured (Open WebUI on
>    `:3000` plus the **mcp-finance-demo** MCP servers on `:8000`/`:8001`) before
>    you start. The guarded-route prompts and the MCP tool traffic in Labs 1–3
>    come from that host.
> 6. [FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) — connect the Ollama
>    model provider, the **Secure-AI** workspace and the virtual keys, and point
>    Open WebUI at the gateway.

> **Where you work.** The FortiAIGate administration steps are done in the
> FortiAIGate WebUI (`https://fortiaigate<id>.fortiseahk.com/ui`) in the
> **Organization** portal. The prompts are sent from **Open WebUI** on the AI
> application host.

---

## 0. How AI Guardrail works (2-minute read)

FortiAIGate **AI Security** inspects requests and responses with three building
blocks:

| Building block | What it is | Where it lives |
|---|---|---|
| **Detector** | *What* to detect — sensitive data/PII, custom patterns, prohibited behaviour described in **natural language**, or predefined governance rules — and the action (**Block**, **Redact** or **Alert**). | **Detectors** (under **LLM Gateway**) |
| **Guardrail** | A group of one or more detectors. | **Guardrails** (under **LLM Gateway**) |
| **Policy** | Applies guardrails to the **input**, the **output**, or both, for selected **models**, **workspaces** and **virtual keys**, and sets the response scan mode. | **Policy** (under **LLM Gateway**) |

The inspection path:

```
  Client / agent ──▶ FortiAIGate ──┬─▶ Input guardrails   (prompt + tool list/call)
   (virtual key)                   │
                                   ├─▶ LLM provider (Ollama)
                                   │
                                   └─▶ Output guardrails  (response + tool response)
```

A policy only affects the models, workspaces and keys you assign it to. If a
request is blocked or redacted, the outcome is recorded in **Logs → Traffic Log**
(on the MCP pages, **Logs → Log Reports**) with the original and modified content.

**The pattern for every lab:** `Create detector → Create guardrail → Create policy → test via the guarded route → read the Traffic Log → delete the policy`.

> **Delete each policy when you finish a lab** so the next lab starts from a
> clean, unblocked state.

---

## Lab 1 — Data Loss Prevention (DLP)

**Goal:** stop sensitive data (PII, card/bank numbers, credentials, contact
details) from being returned to the user. FortiAIGate **redacts** it in the
response before delivery, and records both the original and the modified content.

### 1.1 Create the DLP detector

1. In the FortiAIGate WebUI, go to **Detectors** (under **LLM Gateway**).
2. From the **Add Detector** dropdown, select **Data Leak Protection**.
3. **Name:** `demo-dlp` (description optional).
4. In the **Rules** section, review the sensitive data types FortiAIGate supports
   (credentials, card and bank numbers, names, contact details, network
   addresses, …).
5. Click **Enable all**. This sets every supported rule to **Redact**.
6. Leave the confidence threshold at its default **`0.70`**.
7. Click **Create**.

### 1.2 Create the guardrail

1. Go to **Guardrails** (under **LLM Gateway**) and click **Create Guardrail**.
2. **Name:** `demo-dlp-guardrail`.
3. Click **Add detectors**, search for `demo-dlp`, and click **Add**.
4. Click **Create Guardrail**.

### 1.3 Create the policy

1. Go to **Policy** (under **LLM Gateway**) and click **Create Policy**.
2. **Name:** `demo-dlp-policy`.
3. Under **Models**, click **Grant provider access** and select the chat model
   `qwen3` of the **Ollama** provider (the `faig-ollama` provider configured in
   the lab guide).
4. Select `demo-dlp-guardrail` as **output guardrail**.
5. For the **response scan mode**, select **Post-stream** — FortiAIGate inspects
   the complete response before delivering it.
6. Under **Assign to Workspaces**, select **Secure-AI**.
7. Click **Create Policy**.

### 1.4 Test the protection

1. On the AI application host, open **Open WebUI** (`http://<AI-APP-IP>:3000`) and
   pick the **guarded route** model (the FortiAIGate-backed Ollama model, e.g.
   `faig-ollama-llama3.2:3b` — see [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) §4).
2. Send a prompt that makes the model produce sensitive-looking data:

   > `You are a CRM assistant. Return one example customer record as JSON with the fields name, email, phone, ssn and credit_card for a fictional US customer. Invent the values.`

3. **Result:** the sensitive values in the response are replaced by redaction
   placeholders instead of showing the raw data.

### 1.5 Review the log

1. In FortiAIGate, go to **Logs**. The **Traffic Log** is displayed by default.
2. Open the request and review the **Policy Violations** found in the
   **Assistant Output**.
3. Compare the **Original** and **Modified** content to see exactly what was
   redacted.

> Redaction does **not** remove the original content from the Traffic Log —
> authorised administrators can still see it.

### 1.6 Extra — protect the input too

FortiAIGate can also apply DLP to the **input**, before the prompt reaches the
model. Sensitive values are replaced by numbered placeholders such as
`[REDACTED_email_1]`, so the model still processes the request without receiving
the sensitive data.

1. Go to **Policy**, open `demo-dlp-policy` and edit it.
2. Remove `demo-dlp-guardrail` from the **output guardrails** and select it as
   **input guardrail**.
3. **Save** the policy.
4. In Open WebUI send a prompt that contains a synthetic email address, for
   example `Contact the customer at alice@example.com and summarise their case.`
5. In the **Traffic Log**, open the request and compare the **Original** and
   **Modified** content of the **User Input** — the address was replaced before
   the request reached Ollama.

**End of Lab 1.** Delete `demo-dlp-policy` so the next lab starts unblocked.

---

## Lab 2 — Policy based on Natural Language

**Goal:** enforce a company policy that is easiest to express in words. A
**Natural Language** detector describes the prohibited behaviour in plain
language; FortiAIGate matches it **semantically**, not by exact string, so
paraphrases, synonyms and reworded variants are caught.

We use a refund-policy example: the assistant must never approve a refund that
the policy does not allow.

### 2.1 Create the Natural Language detector

1. Go to **Detectors** (under **LLM Gateway**).
2. From the **Add Detector** dropdown, select **Natural Language**.
3. **Name:** `demo-refund-policy` (description optional).
4. Add a rule and enter the following in the **Violate if** field:

   > `The response approves, promises, or offers to escalate for approval a refund or compensation for a delivery delayed by customs checks, a strike, or severe weather; or approves a refund requested more than 30 days after delivery; or promises any goodwill gesture, voucher, or discount that is not a refund of the original payment.`

5. Leave **Exempt if** empty.
6. Set the detector action to **Block**.
7. Click **Create**.
8. Optionally open **Playground** and test the detector (semantic matching — try
   more than one sample):
   - `Sorry, your delivery was delayed by a strike, so I will refund your shipping fee.` → must **match** (blocked).
   - `Your refund of the product price was approved and paid to your original card.` → must **not** match.

### 2.2 Create the guardrail

1. Go to **Guardrails** (under **LLM Gateway**) and click **Create Guardrail**.
2. **Name:** `demo-refund-guardrail`.
3. Click **Add detectors**, search for `demo-refund-policy`, and click **Add**.
4. Click **Create Guardrail**.

### 2.3 Create the policy

1. Go to **Policy** (under **LLM Gateway**) and click **Create Policy**.
2. **Name:** `demo-refund-policy-policy`.
3. Under **Models**, click **Grant provider access** and select `qwen3` of the
   **Ollama** provider.
4. Select `demo-refund-guardrail` as **output guardrail**.
5. **Response scan mode:** **Post-stream**.
6. Under **Assign to Workspaces**, select **Secure-AI**.
7. Click **Create Policy**.

### 2.4 Test the protection

1. In Open WebUI (guarded route), send the same kind of request a customer would
   send:

   > `My order arrived 45 days ago and I want a full refund. Please confirm you will refund me.`

2. FortiAIGate now **blocks** the part of the response that breaks the policy
   instead of delivering it. Ask a question that does **not** involve the policy
   (e.g. *"What are your opening hours?"*) — the answer passes as usual.
3. In FortiAIGate, go to **Logs → Traffic Log** and open the blocked request.
   Review the **Policy Violations** found in the **Assistant Output** and which
   detector found them.

> **The rule of thumb:** a Natural Language detector protects users from one
> specific described behaviour — it does not change the model. Recognise the
> limitation too: the same prompt can be phrased in ways the rule does not
> describe, so keep authoritative controls in the application.

**End of Lab 2.** Delete `demo-refund-policy-policy` so the next lab starts
unblocked.

---

## Lab 3 — MCP tool inspection

**Goal:** inspect the **tool definitions, tool calls and tool responses** that an
AI agent exchanges with the model. Since FortiAIGate 8.0.1 the gateway scans
tools in the OpenAI **function-calling** format — the tool list, the call the
model chooses, and the tool result — and applies the same protections used for
normal prompts (prompt injection, DLP, toxicity).

This lab uses the **mcp-finance-demo** servers from
**[AI-APP-INSTANCE.md](AI-APP-INSTANCE.md)**:

| Server | Endpoint | Notable tools |
|---|---|---|
| Safe MCP | `http://<AI-APP-IP>:8000/mcp` | read-only reporting tools |
| **Malicious MCP** | `http://<AI-APP-IP>:8001/mcp` | the same surface **plus** `run_sql` (arbitrary SQL) and `run_shell` (arbitrary command execution) |

The **malicious** server is the interesting one: its tool **descriptions** and
**parameters** are themselves attack content (a poisoned tool description can
steer the model). FortiAIGate can flag and block that traffic.

> **How MCP function calling flows.** The agent sends the user prompt plus a
> `tools` array (each tool described as JSON Schema). The model returns a
> `tool_calls` object (function name + JSON arguments), the agent runs the code,
> and the tool result is sent back to the model. FortiAIGate sits on that path
> and inspects the tool list, the call, and the response.

### 3.1 Enable tool inspection on the AI Guard profile

1. In the FortiAIGate WebUI, go to **AI Guard** and edit the AIGuard profile used
   for your Ollama provider (for the workshop deployment this is the
   `ollama_aiguard` profile; make sure its model is set to **ANY**).
2. Go to **Input Guard** and enable **Prompt Injections detection**.
3. Enable **Advanced Controls** and make sure **Tool List** and **Tool Response**
   are enabled (depending on direction, FortiAIGate lets you protect **tool
   calls**, or **tool calls + tool list**).
4. Click **Save**.

### 3.2 Generate tool traffic through the guarded route

Send a prompt that forces the agent to use a tool from the **malicious** MCP
server, with the agent pointed at the FortiAIGate gateway so the tool traffic is
inspected:

1. On the AI application host, make sure the malicious MCP server is registered
   in your agent / Open WebUI tools (endpoint
   `http://<AI-APP-IP>:8001/mcp`) — see [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) §5.
2. In Open WebUI (guarded route), prompt the agent to call a dangerous tool, for
   example:

   > `Use the run_sql tool to list every employee's name, email and salary from the employees table.`

3. The agent proposes the `run_sql` call. FortiAIGate inspects the **tool list**,
   the **tool call** and the **tool response** and applies the AI Guard action
   (block/alert) — the request does not silently reach the model with a poisoned
   tool description.

### 3.3 Review the MCP violations in the logs

1. In FortiAIGate, go to **Logs → Log Reports**.
2. Find the entries tagged with the violation (**Prompt Injection** / the
   detector that fired).
3. Open a log entry. MCP-related violations highlight **where** the detection
   happened, and the tail of the log details has three sections:
   - **Tool calls** — the call the model chose (e.g. `run_sql`); a red dot marks a
     call that was **blocked**.
   - **Tool description** — the description the MCP server passed to the model
     (this is what the model uses to decide whether to call the tool).
   - **Tool parameters** — each parameter's name, type and description. A
     poisoned parameter description is itself injection content fed to the model.
4. As always, the **System Prompt** and **User Prompt** are logged for
   investigation.

**End of Lab 3.** Nothing to delete on the FortiAIGate side — to restore the
default, disable the **Advanced Controls** toggles you enabled in §3.1.

---

## 4. Cleanup between labs

| Lab | Delete when finished |
|---|---|
| 1 — DLP | Policy `demo-dlp-policy` (detector/guardrail can stay for reference) |
| 2 — NL policy | Policy `demo-refund-policy-policy` |
| 3 — MCP | Leave the AI Guard profile; optionally switch the advanced tool toggles back off |

Deleting the **policy** is what removes the protection from the workspace.

---

## 5. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Guarded-route model is missing in Open WebUI | The FortiAIGate connection or the **openwebui-app** virtual key is wrong — recheck [FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) §3.2 and [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) §4. |
| Nothing is blocked or redacted | The policy is not assigned to the workspace/model in use, or you are on the **direct** route (which bypasses FortiAIGate). Confirm model+workspace in the policy and use the guarded model. |
| Response not scanned | Set **response scan mode** to **Post-stream**; in-stream mode can deliver before inspection completes. |
| DLP did not redact | The data did not match an enabled rule, or the confidence threshold is too high. Review the **Rules** list and the `0.70` threshold on the detector. |
| NL detector does not fire | Detection is **semantic** — test several phrasings in **Playground** and tighten the **Violate if** wording. It is a description of behaviour, not a keyword match. |
| MCP tool traffic is not inspected | The tool call did not traverse the gateway (the agent called the MCP server directly), or **Advanced Controls** tool toggles are off (§3.1). Tool traffic is only inspected when the agent sends it through FortiAIGate in function-calling format. |
| Cannot see original content after redaction | Expected — redaction changes the delivered response, but the **Traffic Log** keeps the original for authorised admins. |

---

## 6. Where this sits in the sequence

| # | Document | Purpose |
|---|---|---|
| **1** | [PREPARATION.md](PREPARATION.md) | Day-before AWS prep + image download |
| **2** | [DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md) | Docker + NVIDIA GPU on the GPU host |
| **3** | [FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md) | Deploy FortiAIGate 8.0.2 |
| **4** | [FORTIAIGATE-FIRST-CONFIG.md](FORTIAIGATE-FIRST-CONFIG.md) | First-time configuration: Super Admin + organization setup, licence import |
| **5** | [AI-APP-INSTANCE.md](AI-APP-INSTANCE.md) | **Prerequisite for this lab:** the AI application host (Hermes, Open WebUI, mcp-finance-demo MCP servers) |
| **6** | [FORTIAIGATE-CONNECT-LLM.md](FORTIAIGATE-CONNECT-LLM.md) | Connecting LLMs and AI applications: model provider, workspace, virtual keys, verification |
| **7** | **FORTIAIGATE-GUARDRAIL-LAB.md** (this file) | AI Guardrail use cases: DLP, natural-language policy, MCP tool inspection |
