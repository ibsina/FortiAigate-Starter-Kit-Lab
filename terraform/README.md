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
2. **AWS credentials** for a role that can create the VPC/EC2 resources in the
   region — see [IAM role and permissions for the Terraform runner](#iam-role-and-permissions-for-the-terraform-runner) below.
3. Terraform ≥ 1.5.

## IAM role and permissions for the Terraform runner

Whatever host runs `terraform apply` (this lab runs Terraform from an EC2
"runner" VM) needs an IAM role that can create **and destroy** exactly the
resources in this template. Attach the role to the VM as an **instance profile**
so Terraform picks the credentials up automatically — no static access keys on
the box.

Two documents are shipped in [`iam/`](iam/):

- [`iam/terraform-runner-policy.json`](iam/terraform-runner-policy.json) — the permission policy.
- [`iam/terraform-runner-trust-policy.json`](iam/terraform-runner-trust-policy.json) — the EC2 trust policy.

The runner also needs **outbound internet** (Terraform downloads providers from
`registry.terraform.io`, and the first-boot bootstrap clones the guide repo).

### Permission policy

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "Network",
      "Effect": "Allow",
      "Action": [
        "ec2:CreateVpc", "ec2:DeleteVpc", "ec2:DescribeVpcs", "ec2:ModifyVpcAttribute",
        "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:DescribeSubnets", "ec2:ModifySubnetAttribute",
        "ec2:CreateInternetGateway", "ec2:DeleteInternetGateway", "ec2:AttachInternetGateway",
        "ec2:DetachInternetGateway", "ec2:DescribeInternetGateways",
        "ec2:CreateRouteTable", "ec2:DeleteRouteTable", "ec2:DescribeRouteTables",
        "ec2:CreateRoute", "ec2:DeleteRoute", "ec2:ReplaceRoute",
        "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable"
      ],
      "Resource": "*"
    },
    {
      "Sid": "SecurityGroups",
      "Effect": "Allow",
      "Action": [
        "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup", "ec2:DescribeSecurityGroups",
        "ec2:DescribeSecurityGroupRules", "ec2:AuthorizeSecurityGroupIngress",
        "ec2:AuthorizeSecurityGroupEgress", "ec2:RevokeSecurityGroupIngress",
        "ec2:RevokeSecurityGroupEgress"
      ],
      "Resource": "*"
    },
    {
      "Sid": "KeyPairs",
      "Effect": "Allow",
      "Action": ["ec2:ImportKeyPair", "ec2:DeleteKeyPair", "ec2:DescribeKeyPairs"],
      "Resource": "*"
    },
    {
      "Sid": "Instances",
      "Effect": "Allow",
      "Action": [
        "ec2:RunInstances", "ec2:TerminateInstances", "ec2:StartInstances", "ec2:StopInstances",
        "ec2:DescribeInstances", "ec2:DescribeInstanceStatus", "ec2:DescribeInstanceAttribute",
        "ec2:DescribeInstanceTypes"
      ],
      "Resource": "*"
    },
    {
      "Sid": "Volumes",
      "Effect": "Allow",
      "Action": [
        "ec2:CreateVolume", "ec2:DeleteVolume", "ec2:DescribeVolumes", "ec2:DescribeVolumeStatus",
        "ec2:ModifyVolume", "ec2:AttachVolume", "ec2:DetachVolume"
      ],
      "Resource": "*"
    },
    {
      "Sid": "ReadOnlyLookups",
      "Effect": "Allow",
      "Action": [
        "ec2:DescribeImages", "ec2:DescribeAvailabilityZones", "ec2:DescribeAccountAttributes",
        "ec2:DescribeRegions", "ec2:DescribeNetworkInterfaces"
      ],
      "Resource": "*"
    },
    {
      "Sid": "Tagging",
      "Effect": "Allow",
      "Action": ["ec2:CreateTags", "ec2:DeleteTags", "ec2:DescribeTags"],
      "Resource": "*"
    }
  ]
}
```

> The template does not create IAM resources, so no `iam:*` permissions are
> required. If you switch to an S3 remote backend later, add the matching `s3:`
> (and `dynamodb:` for locking) actions.

### Trust policy

Lets an EC2 instance assume the role (the runner VM):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Service": "ec2.amazonaws.com" },
      "Action": "sts:AssumeRole"
    }
  ]
}
```

### Create the role and attach it to the runner VM

Run from the `terraform/` directory (needs an admin/identity that can manage IAM):

```bash
RUNNER_ID="$(curl -s http://169.254.169.254/latest/meta-data/instance-id)"   # the runner VM
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"

# 1. permission policy
aws iam create-policy \
  --policy-name FortiAIgate-Lab-Terraform \
  --policy-document file://iam/terraform-runner-policy.json

# 2. role + trust policy, then attach the policy
aws iam create-role --role-name FortiAIgate-Lab-Terraform-Role \
  --assume-role-policy-document file://iam/terraform-runner-trust-policy.json
aws iam attach-role-policy --role-name FortiAIgate-Lab-Terraform-Role \
  --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/FortiAIgate-Lab-Terraform"

# 3. instance profile, and attach it to the runner VM
aws iam create-instance-profile --instance-profile-name FortiAIgate-Lab-Terraform-Role
aws iam add-role-to-instance-profile \
  --instance-profile-name FortiAIgate-Lab-Terraform-Role \
  --role-name FortiAIgate-Lab-Terraform-Role
aws ec2 associate-iam-instance-profile --instance-id "$RUNNER_ID" \
  --iam-instance-profile Name=FortiAIgate-Lab-Terraform-Role
```

Confirm the runner now sees the role (give the instance-profile metadata a few
seconds to propagate before `terraform apply`):

```bash
aws sts get-caller-identity    # should show arn:aws:sts::<acct>:assumed-role/FortiAIgate-Lab-Terraform-Role/...
```

### Notes

- Most EC2 create/list actions do not support resource-level permissions, so the
  statements use `Resource: "*"`. Run this role only in a dedicated lab account,
  and/or narrow it with a condition on each statement, e.g.
  `"Condition": { "StringEquals": { "aws:RequestedRegion": "ap-northeast-2" } }`.
- If your runner obtains credentials by **assuming a role** instead of using an
  instance profile, attach `iam/terraform-runner-policy.json` to that role
  directly — for example the `terraform-role-ec2` role assumed in this lab; no
  instance profile is needed.
- The policy is scoped to what this template creates. Adding resources (remote
  state, extra services) means extending the policy.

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
