# Terraform — FortiAIgate Starter Kit Lab

One `terraform apply` provisions the whole lab environment described in
**[PREPARATION.md](../PREPARATION.md)**, and (optionally) bootstraps both hosts
with the scripts from **[DOCKER-NVIDIA-GPU.md](../DOCKER-NVIDIA-GPU.md)** and
**[AI-APP-INSTANCE.md](../AI-APP-INSTANCE.md)**.

## What it creates

| Resource | Matches |
|---|---|
| VPC `10.0.0.0/16` + public subnet `10.0.1.0/24` + IGW + public route table (auto-assign public IPv4) | PREPARATION.md Step 3 |
| Security group `<name_prefix>-SG` — SSH 22 + lab ports, **from `admin_cidr` only** | PREPARATION.md Step 5 |
| SSH key pair `FortiAIgate-Lab-Key` (generated, `.pem` written locally) | PREPARATION.md Step 4 |
| **AI-Application** `t3a.medium`, 30 GiB gp3 | PREPARATION.md Step 6 |
| **FortiAIGate** `g6e.2xlarge` (NVIDIA L40S), 200 GiB gp3 | PREPARATION.md Step 7 |
| First-boot bootstrap of both hosts (user_data) | DOCKER-NVIDIA-GPU.md + AI-APP-INSTANCE.md |

Both instances land in the **same VPC, public subnet and AZ**, with public IPs,
exactly as the prep guide requires.

## Prerequisites (do these first)

1. **GPU service quota.** In the target account/region, *Running On-Demand G and
   VT instances* must be **≥ 8 vCPUs** (Service Quotas → Amazon EC2). Terraform
   cannot grant this — request it early, approval is slow. Without it,
   `g6e.2xlarge` launch fails.
2. **AWS credentials** for a role that can create VPC/EC2/IAM-key resources in the
   region (e.g. the `terraform-role-ec2` assumption used in this lab).
3. Terraform ≥ 1.5.

## Usage

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars — at minimum set admin_cidr to your own source CIDR

terraform init
terraform plan
terraform apply
```

At the end Terraform prints the SSH commands, the FortiAIGate WebUI URL, the
Open WebUI URL, the MCP endpoints, and the `stop_instances` command.

### Day-before prep = STOP, not terminate

The guide's prep step downloads the images and then **stops** both instances.
Either:

- set `instance_state = "stopped"` in `terraform.tfvars` and re-`apply`, or
- run the printed command:

  ```bash
  aws ec2 stop-instances --region ap-northeast-2 --instance-ids <gpu-id> <app-id>
  ```

Stopping preserves the EBS volumes and the downloaded images and stops the GPU
billing; **terminating destroys them**. Restart ~30 min before the session (GPU
capacity on a stopped `g6e.2xlarge` is not guaranteed, and the GPU UUID changes
across stop/start — see `fortigate-aws-restart`).

## Key options

| Variable | Default | Notes |
|---|---|---|
| `aws_region` | `ap-northeast-2` | Seoul (has g6e capacity) |
| `admin_cidr` | `176.23.0.0/16` | **Set this** — the only allowed source for SSH + lab ports |
| `existing_key_pair` | `""` | Set to reuse an existing EC2 key pair (no `.pem` written) |
| `instance_state` | `running` | `stopped` for the day-before prep |
| `bootstrap_gpu_host` | `true` | Run the Docker+NVIDIA installer on first boot |
| `bootstrap_app_host` | `true` | Run the Hermes+Open WebUI+MCP installer on first boot |
| `download_faig_images` | `false` | Also pull the big FortiAIGate 8.0.2 archives |

Full list with descriptions: `variables.tf` and `terraform.tfvars.example`.

## After apply — continue the guide

1. **[FORTIAIGATE-DEPLOY.md](../FORTIAIGATE-DEPLOY.md)** — deploy FortiAIGate on
   the GPU host.
2. **[FORTIAIGATE-FIRST-CONFIG.md](../FORTIAIGATE-FIRST-CONFIG.md)** — first-time
   configuration.
3. **[FORTIAIGATE-CONNECT-LLM.md](../FORTIAIGATE-CONNECT-LLM.md)** — connect the
   LLM and AI applications.
4. **[FORTIAIGATE-GUARDRAIL-LAB.md](../FORTIAIGATE-GUARDRAIL-LAB.md)** — the AI
   Guardrail use cases.

## Notes / limitations

- The `user_data` bootstrap runs the repo's installer scripts as **root** at first
  boot; watch progress in `/var/log/lab-bootstrap.log`. The NVIDIA driver install
  may need a **reboot** before `docker run --gpus all` works.
- `instance_state` stops/starts instances in place; it does not recreate them.
- The generated private key (`FortiAIgate-Lab-Key.pem`) is written to the
  `terraform/` directory and is git-ignored — keep it safe.

## Destroy

```bash
terraform destroy
```

Terminates both instances and the network. Any FortiAIGate images/data on the EBS
volumes are lost.
