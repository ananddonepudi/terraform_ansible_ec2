terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# -----------------------------
# VARIABLES
# -----------------------------

variable "public_key" {
  description = "Public key for EC2 SSH access"
  type        = string
}

variable "instance_type" {
  default = "t3.micro"
}

# -----------------------------
# Fetch AMIs
# -----------------------------

# Amazon Linux 2
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

# Ubuntu 22.04 LTS
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------
# Get Default VPC and Subnets
# -----------------------------

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# -----------------------------
# Key Pair
# -----------------------------

resource "aws_key_pair" "this" {
  key_name   = "pipeline-key"
  public_key = var.public_key
}

# -----------------------------
# Security Group
# -----------------------------

resource "aws_security_group" "ec2_sg" {
  name        = "ec2-linux-sg"
  description = "Allow SSH and HTTP"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]  # ⚠️ Restrict in production
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# -----------------------------
# IAM ROLE (SSM Access)
# -----------------------------

resource "aws_iam_role" "ec2_role" {
  name = "ec2-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm_attach" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  name = "ec2-ssm-profile"
  role = aws_iam_role.ec2_role.name
}

# -----------------------------
# Amazon Linux 2 EC2
# -----------------------------

resource "aws_instance" "amazon_linux_instance" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnets.default.ids[0]
  key_name                    = aws_key_pair.this.key_name
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = true

  tags = {
    Name = "amazon-linux-instance"
  }
}

# -----------------------------
# Ubuntu 22.04 EC2
# -----------------------------

resource "aws_instance" "ubuntu_instance" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnets.default.ids[0]
  key_name                    = aws_key_pair.this.key_name
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = true

  tags = {
    Name = "ubuntu-instance"
  }
}

# -----------------------------
# OUTPUTS
# -----------------------------

output "amazon_linux_public_ip" {
  value = aws_instance.amazon_linux_instance.public_ip
}

output "amazon_linux_private_ip" {
  value = aws_instance.amazon_linux_instance.private_ip
}

output "ubuntu_public_ip" {
  value = aws_instance.ubuntu_instance.public_ip
}

output "ubuntu_private_ip" {
  value = aws_instance.ubuntu_instance.private_ip
}