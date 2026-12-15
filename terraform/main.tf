provider "aws" {
  region = var.aws_region
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  az               = var.availability_zone != "" ? var.availability_zone : data.aws_availability_zones.available.names[0]
  use_existing_key = var.existing_key_pair != ""
  key_name         = local.use_existing_key ? var.existing_key_pair : var.key_name

  common_tags = merge(
    {
      Project  = var.name_prefix
      Workshop = "FortiAIGate-Starter-Kit"
    },
    var.tags,
  )
}

# ---------------------------------------------------------------------------
# Ubuntu 22.04 LTS AMI (Canonical)
# ---------------------------------------------------------------------------
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = [var.ubuntu_ami_name_filter]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : data.aws_ami.ubuntu.id
}

# ---------------------------------------------------------------------------
# VPC + public subnet + internet gateway + route table
# ---------------------------------------------------------------------------
resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, { Name = var.name_prefix })
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id

  tags = merge(local.common_tags, { Name = "${var.name_prefix}-igw" })
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = local.az
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, { Name = "${var.name_prefix}-public" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id

  tags = merge(local.common_tags, { Name = "${var.name_prefix}-public-rt" })
}

resource "aws_route" "default" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.lab.id
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# ---------------------------------------------------------------------------
# Security group — SSH + lab ports, admin CIDR only
# ---------------------------------------------------------------------------
resource "aws_security_group" "lab" {
  name        = "${var.name_prefix}-SG"
  description = "FortiAIGate Hands-on Lab"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  dynamic "ingress" {
    for_each = toset(concat(var.gateway_ports, var.app_ports))
    content {
      description = "Lab port"
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = [var.admin_cidr]
    }
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, { Name = "${var.name_prefix}-SG" })
}

# ---------------------------------------------------------------------------
# SSH key pair — either generate one, or use an existing pair
# ---------------------------------------------------------------------------
resource "tls_private_key" "lab" {
  count     = local.use_existing_key ? 0 : 1
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "lab" {
  count      = local.use_existing_key ? 0 : 1
  key_name   = var.key_name
  public_key = tls_private_key.lab[0].public_key_openssh

  tags = merge(local.common_tags, { Name = var.key_name })
}

resource "local_file" "private_key" {
  count           = local.use_existing_key ? 0 : 1
  content         = tls_private_key.lab[0].private_key_pem
  filename        = "${path.module}/${var.key_name}.pem"
  file_permission = "0400"
}
