# ---------------------------------------------------------------------------
# AI application host (t3a.medium, no GPU) — AI-APP-INSTANCE.md
#   Hermes Agent + Docker/Compose + Open WebUI + mcp-finance-demo MCP servers
# ---------------------------------------------------------------------------
resource "aws_instance" "app" {
  ami                         = local.ami_id
  instance_type               = var.app_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.lab.id]
  key_name                    = local.key_name
  associate_public_ip_address = true

  user_data = var.bootstrap_app_host ? templatefile(
    "${path.module}/user_data/app_host.sh.tftpl",
    {
      repo_url = var.repo_url
      repo_ref = var.repo_ref
    }
  ) : null

  root_block_device {
    volume_size = var.app_root_volume_gb
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.common_tags, { Name = "AI-Application" })

  lifecycle {
    # user_data edits should not force a rebuild of a prepared host
    ignore_changes = [user_data]
  }
}

# ---------------------------------------------------------------------------
# FortiAIGate GPU host (g6e.2xlarge, NVIDIA L40S) — DOCKER-NVIDIA-GPU.md
# ---------------------------------------------------------------------------
resource "aws_instance" "gpu" {
  ami                         = local.ami_id
  instance_type               = var.gpu_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.lab.id]
  key_name                    = local.key_name
  associate_public_ip_address = true

  user_data = var.bootstrap_gpu_host ? templatefile(
    "${path.module}/user_data/gpu_host.sh.tftpl",
    {
      repo_url             = var.repo_url
      repo_ref             = var.repo_ref
      download_faig_images = var.download_faig_images
    }
  ) : null

  root_block_device {
    volume_size = var.gpu_root_volume_gb
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.common_tags, { Name = "FortiAIGate" })

  lifecycle {
    ignore_changes = [user_data]
  }
}

# ---------------------------------------------------------------------------
# Instance state — lets the day-before PREPARATION step ("stop both instances")
# be driven by Terraform: set instance_state = "stopped" and re-apply to stop
# (saves GPU cost), set it back to "running" to restart for the workshop.
# ---------------------------------------------------------------------------
resource "aws_ec2_instance_state" "app" {
  instance_id = aws_instance.app.id
  state       = var.instance_state
}

resource "aws_ec2_instance_state" "gpu" {
  instance_id = aws_instance.gpu.id
  state       = var.instance_state
}
