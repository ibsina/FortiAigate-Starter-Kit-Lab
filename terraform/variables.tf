# ---------------------------------------------------------------------------
# Region / naming
# ---------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region for the lab (Seoul has the g6e GPU capacity)."
  type        = string
  default     = "ap-northeast-2"
}

variable "name_prefix" {
  description = "Prefix for the VPC / subnet / security-group names (the EC2 Name tags follow the guide: AI-Application and FortiAIGate)."
  type        = string
  default     = "FortiAIgate-Lab"
}

variable "tags" {
  description = "Extra tags applied to every resource."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Access
# ---------------------------------------------------------------------------
variable "admin_cidr" {
  description = "Your admin source CIDR — the ONLY network allowed to SSH and reach the lab ports. Never 0.0.0.0/0."
  type        = string
  default     = "176.23.0.0/16"
}

variable "key_name" {
  description = "Name of the SSH key pair to create (matches FortiAIgate-Lab-Key in the guide). Ignored when existing_key_pair is set."
  type        = string
  default     = "FortiAIgate-Lab-Key"
}

variable "existing_key_pair" {
  description = "Use an ALREADY-existing EC2 key pair by name (no key is generated and no .pem is written). Leave empty to have Terraform create one."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------
variable "instance_state" {
  description = "Desired state of both instances. Set to \"stopped\" to reproduce the day-before PREPARATION step (stop after the images are downloaded, to save GPU cost)."
  type        = string
  default     = "running"

  validation {
    condition     = contains(["running", "stopped"], var.instance_state)
    error_message = "instance_state must be \"running\" or \"stopped\"."
  }
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR block for the lab VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the single public subnet."
  type        = string
  default     = "10.0.1.0/24"
}

variable "availability_zone" {
  description = "AZ for the public subnet. Empty = first available AZ in the region (pick one that offers g6e.2xlarge)."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Images / instances
# ---------------------------------------------------------------------------
variable "ami_id" {
  description = "Override the AMI. Empty = newest Canonical Ubuntu 22.04 (jammy) x86_64 image."
  type        = string
  default     = ""
}

variable "ubuntu_ami_name_filter" {
  description = "AMI name filter used when ami_id is empty."
  type        = string
  default     = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
}

variable "gpu_instance_type" {
  description = "FortiAIGate GPU host instance type."
  type        = string
  default     = "g6e.2xlarge" # 1x NVIDIA L40S, 8 vCPU, 64 GiB
}

variable "app_instance_type" {
  description = "AI application host instance type (no GPU)."
  type        = string
  default     = "t3a.medium" # 2 vCPU, 4 GiB
}

variable "gpu_root_volume_gb" {
  description = "Root EBS volume size (GiB) for the FortiAIGate GPU host."
  type        = number
  default     = 200
}

variable "app_root_volume_gb" {
  description = "Root EBS volume size (GiB) for the AI application host."
  type        = number
  default     = 30
}

# ---------------------------------------------------------------------------
# Security-group ports (opened to admin_cidr only)
# ---------------------------------------------------------------------------
variable "gateway_ports" {
  description = "FortiAIGate WebUI / gateway ports on the GPU host (443 HTTPS, 8081 HTTP redirect)."
  type        = list(number)
  default     = [443, 8081]
}

variable "app_ports" {
  description = "AI application host ports (Open WebUI 3000, MCP safe 8000, MCP malicious 8001, optional 8080)."
  type        = list(number)
  default     = [3000, 8000, 8001, 8080]
}

# ---------------------------------------------------------------------------
# Host bootstrap (user_data)
# ---------------------------------------------------------------------------
variable "bootstrap_gpu_host" {
  description = "Run the DOCKER-NVIDIA-GPU.md installer (scripts/install-docker-nvidia-gpu.sh) on the GPU host at first boot."
  type        = bool
  default     = true
}

variable "bootstrap_app_host" {
  description = "Run the AI-APP-INSTANCE.md installer (scripts/setup-ai-app-instance.sh) on the application host at first boot."
  type        = bool
  default     = true
}

variable "download_faig_images" {
  description = "Also run scripts/download-faig.sh on the GPU host (large: the 12 FortiAIGate 8.0.2 archives). Needs the workshop download server to be reachable."
  type        = bool
  default     = false
}

variable "repo_url" {
  description = "Git URL of the guide/scripts repo cloned onto both hosts."
  type        = string
  default     = "https://github.com/ibsina/Fortiaigate-docker-setup.git"
}

variable "repo_ref" {
  description = "Git ref (branch/tag) cloned onto both hosts."
  type        = string
  default     = "main"
}
