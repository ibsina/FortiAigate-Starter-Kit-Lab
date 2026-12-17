# FortiAIgate 8.0.2 Workshop — Lab Preparation Guide

**Do this at least one day before the workshop.**

In preparation for the upcoming **FortiAIgate 8.0.2 Technical Enablement and
Hands-on Workshop**, please complete the following lab preparation activities at
least **one day before the workshop**. Completing these prerequisites in advance
ensures that everyone has a functional lab environment and can maximise the time
available during the hands-on session.

The preparation consists of three main activities:

1. Prepare the AWS environment.
2. Obtain the FortiAIgate 8.0.2 installation images.
3. Validate the environment and stop the EC2 instances.

> **IMPORTANT:** Please **stop both EC2 instances** immediately after completing
> the preparation and downloading the FortiAIgate installation images, to
> minimise unnecessary AWS charges.

---

## Contents

- [1. Prepare the AWS Environment](#1-prepare-the-aws-environment)
- [2. Obtain FortiAIgate 8.0.2 Installation Images](#2-obtain-fortiaigate-802-installation-images)
- [3. Stop Both EC2 Instances — Mandatory](#3-stop-both-ec2-instances--mandatory)
- [4. Final Lab Preparation Checklist](#4-final-lab-preparation-checklist)

---

# 1. Prepare the AWS Environment

> **AWS ACCOUNT REQUIREMENTS — READ THIS FIRST.**
>
> This lab requires a **Paid-plan AWS account with billing history** that can use
> the **Asia Pacific (Seoul) `ap-northeast-2`** Region. A brand-new AWS
> **Free plan** account (the default "new AWS experience" sign-up) **cannot run
> this lab**, for the reasons below.
>
> | Requirement | Why it matters |
> |---|---|
> | **Paid account plan** — or an account created with the classic / advanced sign-up | A Free-plan account is pinned to a **single AWS Region chosen by AWS** from your contact address (currently `us-east-2`, `eu-north-1` or `ap-southeast-2`). **Seoul is not available**, the console Region selector is removed, and a guardrail blocks resource creation in other Regions. Enabling Seoul requires upgrading to the **Paid plan** and then activating advanced features. |
> | **Advanced AWS features activated** — mandatory | Access to additional Regions, opt-in Regions, multi-Region capability and the console **Region selector** is only granted once advanced features are activated. AWS requires the account to be **upgraded to the Paid plan first**, and activation **cannot be reversed**. See **[Activate advanced AWS features](https://docs.aws.amazon.com/accounts/latest/reference/activate-advanced-features.html)**. |
> | **G/VT On-Demand quota of at least 8 vCPUs** | `g6e.2xlarge` needs 8 vCPUs. The **Running On-Demand G and VT instances** quota (`L-DB2E81BA`) **defaults to 0**, so the launch fails with `VcpuLimitExceeded` until it is raised. Request it **days in advance** — approval is not instant, and a new account with no billing history may be refused. |
> | **Budget awareness** | `g6e.2xlarge` is **not** Free-Tier eligible. On-Demand list price in Seoul is roughly **USD 2.76 per hour** (about **USD 66 per day**). Free-Tier credits (USD 100–200, valid 6 months) cover only about **72 hours** of GPU time, and a Free plan **closes the account** when the credits run out. The `t3a.medium` application host is not Free-Tier eligible either. |
>
> Free-Tier **credits** are not themselves region-restricted — they apply in all
> Regions except China and AWS GovCloud. It is the new Free-plan **account model**
> that blocks Seoul.
>
> **Confirm these four things before the workshop:**
>
> 1. Your account plan is **Paid** (AWS Settings → Billing → Upgrade plan).
> 2. **Advanced AWS features are activated.** Open [AWS Settings](https://settings.aws.com),
>    choose **Projects → Actions → Explore advanced features**, and complete the
>    activation. This is what restores the **Region selector** and access to
>    additional Regions. Activation **cannot be reversed** — read
>    [Activate advanced AWS features](https://docs.aws.amazon.com/accounts/latest/reference/activate-advanced-features.html)
>    before you confirm.
> 3. The **Region selector** is visible in the console header and can be set to
>    **Asia Pacific (Seoul)**. If the selector is missing, the account is still on
>    the new Free plan — upgrade it and activate advanced features as in step 2.
> 4. **Service Quotas → Amazon EC2 → Running On-Demand G and VT instances** shows
>    an applied value of **8 vCPUs or more**.

## Step 1 – Prepare an AWS Account

Each participant must have an active AWS account with sufficient permissions to
create and manage VPC and EC2 resources.

If you do not have an AWS account, please create one using the following
references:

- AWS Account Registration: <https://aws.amazon.com/free/>
- AWS Account Creation Guide: <https://docs.aws.amazon.com/accounts/latest/reference/manage-acct-creating.html>
- AWS Management Console: <https://console.aws.amazon.com/>

Please ensure that your AWS account is fully activated and has sufficient
service quotas to launch GPU-based EC2 instances.

## Step 2 – Select the AWS Region

For this workshop, we will use the AWS Seoul region, where the required GPU
instance type is available.

| Parameter | Configuration |
|---|---|
| AWS Region | Asia Pacific (Seoul) |
| Region Code | ap-northeast-2 |
| GPU Instance Type | g6e.2xlarge |
| Purchasing Option | On-Demand |

AWS Seoul EC2 Console:

<https://ap-northeast-2.console.aws.amazon.com/ec2/home?region=ap-northeast-2>

### Verify GPU Service Quota

Before creating the EC2 instances:

1. Navigate to AWS Service Quotas.
2. Select AWS services.
3. Search for Amazon Elastic Compute Cloud (Amazon EC2).
4. Search for **Running On-Demand G and VT instances**.
5. Ensure that the applied quota is at least 8 vCPUs.
6. Request a quota increase if necessary.

AWS Service Quotas Console:

<https://console.aws.amazon.com/servicequotas/home?region=ap-northeast-2>

Please perform this verification as early as possible, as quota approval may
require additional time.

## Step 3 – Create a VPC and Public Subnet

Navigate to **VPC > Your VPCs > Create VPC**.

Select **VPC and more** under Resources to create.

Use the following configuration:

| Parameter | Configuration |
|---|---|
| Name tag | FortiAIgate-Lab |
| IPv4 CIDR block | 10.0.0.0/16 |
| IPv6 CIDR block | None |
| Tenancy | Default |
| Number of Availability Zones | 1 |
| Number of public subnets | 1 |
| Number of private subnets | 0 |
| Public subnet CIDR | 10.0.1.0/24 |
| NAT gateways | None |
| VPC endpoints | None |
| DNS hostnames | Enabled |
| DNS resolution | Enabled |

Select an Availability Zone that supports the required `g6e.2xlarge` instance
type.

Click **Create VPC**.

### Verify the VPC Configuration

Ensure that the following resources have been created:

- VPC
- Public subnet
- Internet gateway attached to the VPC
- Public route table
- Default route (0.0.0.0/0) pointing to the Internet Gateway
- Route table association with the public subnet

Navigate to **VPC > Subnets**, select the public subnet, and enable
**Auto-assign public IPv4 address** under subnet settings.

AWS VPC Creation Guide:

<https://docs.aws.amazon.com/vpc/latest/userguide/create-vpc.html>

## Step 4 – Create an EC2 SSH Key Pair

An SSH key pair is required to securely access both Ubuntu EC2 instances.

1. Navigate to the EC2 Management Console.
2. Under **Network & Security**, select **Key Pairs**.
3. Click **Create key pair**.
4. Configure the following parameters:

| Parameter | Configuration |
|---|---|
| Name | FortiAIgate-Lab-Key |
| Key pair type | RSA |
| Private key file format | .pem |

5. Click **Create key pair**.
6. The private key file (`FortiAIgate-Lab-Key.pem`) will be automatically
   downloaded to your computer.
7. Store the private key in a secure location.

The same key pair can be used for both EC2 instances.

For macOS and Linux users, open a terminal, navigate to the directory containing
the downloaded key, and configure its permissions:

```bash
chmod 400 FortiAIgate-Lab-Key.pem
```

**Important:** Do not share your private key with anyone. AWS does not allow you
to download the same generated private key again.

AWS Key Pair Creation Guide:

<https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/create-key-pairs.html>

## Step 5 – Create Security Groups

Navigate to **EC2 > Network & Security > Security Groups > Create security
group**.

Create a security group using the following configuration:

| Parameter | Configuration |
|---|---|
| Security group name | FortiAIgate-Lab-SG |
| Description | FortiAIgate Hands-on Lab |
| VPC | Previously created lab VPC |

Configure the following inbound rules:

| Type | Protocol | Port | Source |
|---|---|---|---|
| SSH | TCP | 22 | My IP |

Retain the default outbound rule:

| Type | Protocol | Port | Destination |
|---|---|---|---|
| All traffic | All | All | 0.0.0.0/0 |

Additional application-specific ports and communication rules between the EC2
instances will be configured during the hands-on session.

For security reasons, please do not expose SSH or management interfaces to
unrestricted internet access.

AWS Security Group Guide:

<https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-security-groups.html>

## Step 6 – Launch the AI Application EC2 Instance

Navigate to **EC2 > Instances > Launch instances**.

Configure the following parameters:

| Parameter | Configuration |
|---|---|
| Name | AI-Application |
| AWS Region | Asia Pacific (Seoul) |
| AMI | Ubuntu Server |
| Architecture | 64-bit (x86) |
| Instance type | t3a.medium |
| vCPU | 2 |
| Memory | 4 GiB |
| Key pair | FortiAIgate-Lab-Key |
| VPC | Previously created lab VPC |
| Subnet | Previously created public subnet |
| Auto-assign public IP | Enable |
| Security group | FortiAIgate-Lab-SG |
| Root storage | 30 GiB |
| Storage type | gp3 |

Click **Launch instance**.

This instance will be used to host the following applications during the
workshop:

- HR AI Assistant
- Open WebUI
- MCP Server

No application installation is required at this stage.

## Step 7 – Launch the FortiAIgate GPU EC2 Instance

Navigate to **EC2 > Instances > Launch instances**.

Configure the following parameters:

| Parameter | Configuration |
|---|---|
| Name | FortiAIgate |
| AWS Region | Asia Pacific (Seoul) |
| AMI | Ubuntu Server |
| Architecture | 64-bit (x86) |
| Instance type | g6e.2xlarge |
| vCPU | 8 |
| Memory | 64 GiB |
| GPU | 1 × NVIDIA L40S |
| GPU memory | 48 GB |
| Key pair | FortiAIgate-Lab-Key |
| VPC | Previously created lab VPC |
| Subnet | Same public subnet as AI-Application |
| Auto-assign public IP | Enable |
| Security group | FortiAIgate-Lab-SG |
| Root storage | 200 GiB |
| Storage type | gp3 |

Click **Launch instance**.

This instance will be used to deploy FortiAIgate 8.0.2 during the hands-on
session.

**Important:** Both EC2 instances must be located in the same VPC, public subnet
and Availability Zone.

AWS EC2 Getting Started Guide:

<https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/EC2_GetStarted.html>

## Step 8 – Verify SSH Connectivity

Navigate to **EC2 > Instances** and ensure that both instances are running and
have passed their status checks.

Identify and record the public and private IPv4 addresses of both instances.

From your computer, open Terminal or Windows PowerShell and connect to the AI
Application instance:

```bash
ssh -i FortiAIgate-Lab-Key.pem ubuntu@<AI-APP-PUBLIC-IP>
```

Connect to the FortiAIgate instance:

```bash
ssh -i FortiAIgate-Lab-Key.pem ubuntu@<FORTIAIGATE-PUBLIC-IP>
```

Replace the IP address placeholders with the actual public IPv4 addresses of
your EC2 instances.

Verify internet connectivity from both instances:

```bash
curl -I https://github.com
```

Verify available disk space:

```bash
df -h
```

Ensure that SSH access and internet connectivity are working before proceeding.

AWS SSH Connection Guide:

<https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/connect-linux-inst-ssh.html>

---

# 2. Obtain FortiAIgate 8.0.2 Installation Images

We have prepared a download server and a script to simplify downloading the
required FortiAIgate installation images.

The download script is available in the following GitHub repository:

<https://github.com/ibsina/Fortiaigate-docker-setup/tree/main>

> **All commands in this section must be executed on the FortiAIgate GPU EC2
> instance (g6e.2xlarge).**

## Step 1 – Connect to the FortiAIgate Instance

```bash
ssh -i FortiAIgate-Lab-Key.pem ubuntu@<FORTIAIGATE-PUBLIC-IP>
```

## Step 2 – Prepare the Download Utilities

Ensure that the required download utilities are available:

```bash
sudo apt update
sudo apt install -y curl wget
```

## Step 3 – Download the FortiAIgate Download Script

```bash
cd ~
wget https://raw.githubusercontent.com/ibsina/Fortiaigate-docker-setup/main/scripts/download-faig.sh
```

The script is also available at:

<https://github.com/ibsina/Fortiaigate-docker-setup/blob/main/scripts/download-faig.sh>

## Step 4 – Execute the Download Script

Review the script and ensure that it contains the registry address provided by
the workshop organiser.

Make the script executable:

```bash
chmod +x download-faig.sh
```

Execute the script:

```bash
./download-faig.sh
```

The script will automatically:

- Download the required FortiAIgate 8.0.2 installation archives.
- Resume interrupted downloads where supported.
- Download the SHA-256 checksum file.
- Verify the integrity of the downloaded files.
- Store all installation files in `~/faig0055`.

Please allow sufficient time for the download to complete, as the installation
images are large.

If the download is interrupted, execute the script again to resume the download
where supported.

## Step 5 – Verify the Download

Once the script has completed successfully, you should see the following
message:

```text
========================================
All files downloaded and verified.
Location: /home/ubuntu/faig0055
========================================
```

Verify the downloaded files:

```bash
ls -lh ~/faig0055/
```

Check the total size of the downloaded files:

```bash
du -sh ~/faig0055/
```

Verify the remaining disk space:

```bash
df -h
```

> **Please do not install FortiAIgate at this stage.** The installation and
> configuration will be performed together during the hands-on session.
>
> **Next:** on the FortiAIgate GPU instance, continue with
> **[DOCKER-NVIDIA-GPU.md](DOCKER-NVIDIA-GPU.md)** (Docker + NVIDIA GPU prerequisites) and then
> **[FORTIAIGATE-DEPLOY.md](FORTIAIGATE-DEPLOY.md)** (the deployment itself).

---

# 3. Stop Both EC2 Instances – Mandatory

> **IMPORTANT:** After successfully completing the lab preparation and
> downloading the FortiAIgate installation images, please **stop both EC2
> instances immediately** to minimise AWS compute charges.

The GPU-based `g6e.2xlarge` instance has a significantly higher hourly cost than
a standard EC2 instance.

To stop the instances:

1. Log in to the AWS Management Console.
2. Select the Asia Pacific (Seoul) region.
3. Navigate to **EC2 > Instances**.
4. Select both instances:
   - AI-Application (t3a.medium)
   - FortiAIgate (g6e.2xlarge)
5. Select **Instance state > Stop instance**.
6. Confirm the action.
7. Verify that both instances show the **Stopped** status.

**STOP the instances. DO NOT TERMINATE them.**

Stopping the instances will preserve the downloaded installation files and other
data stored on their EBS volumes.

Please note:

- EC2 compute charges stop when the instances are stopped.
- EBS storage and other applicable resource charges may continue.
- Automatically assigned public IPv4 addresses may change after restarting.
- GPU capacity is not guaranteed to be immediately available when restarting a
  stopped instance.

Please restart both instances at least 30 minutes before the hands-on session
and verify SSH connectivity.

AWS Stop and Start EC2 Instance Guide:

<https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/Stop_Start.html>

---

# 4. Final Lab Preparation Checklist

Please ensure that all the following activities have been completed:

- [ ] AWS account is active and on the **Paid plan** (not the new Free plan).
- [ ] The console **Region selector** is available and **Asia Pacific (Seoul)** is selected.
- [ ] **Running On-Demand G and VT instances** quota is **8 vCPUs or more** (requested in advance if it was 0).
- [ ] VPC and public subnet are created.
- [ ] Internet gateway and public route table are configured.
- [ ] SSH key pair is created and securely stored.
- [ ] Security group is configured.
- [ ] AI Application EC2 instance (t3a.medium) is provisioned.
- [ ] FortiAIgate EC2 instance (g6e.2xlarge) is provisioned.
- [ ] Both instances are located in the same public subnet.
- [ ] Both instances have public IPv4 addresses.
- [ ] SSH connectivity to both instances is verified.
- [ ] Internet connectivity is verified.
- [ ] FortiAIgate download script is downloaded from GitHub.
- [ ] FortiAIgate 8.0.2 installation images are downloaded and verified.
- [ ] Both EC2 instances are stopped.

If you encounter any issues during the preparation, particularly with AWS
account activation, GPU service quotas, GPU instance availability or downloading
the FortiAIgate installation images, please contact the workshop organiser in
advance.

Thank you for your cooperation, and I look forward to seeing you at the
workshop.
