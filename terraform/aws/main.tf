terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile
}

resource "aws_instance" "ac_server" {
  ami           = var.ami_id
  instance_type = var.instance_type

  key_name = var.key_name

  monitoring                           = false
  instance_initiated_shutdown_behavior = "stop"

  cpu_options {
    core_count       = 2
    threads_per_core = 1
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.acsm.id]
  associate_public_ip_address = true

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
    iops                  = 3000
    throughput            = 125
  }

  tags = {
    Name = "AC-SERVER"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [associate_public_ip_address]
  }
}

resource "aws_security_group" "acsm" {
  name        = "acsm-security-group"
  description = "ACSM Security Group"
  vpc_id      = var.vpc_id

  tags = {
    Name        = "ACSM-Security-Group"
    Project     = "ACSM-Infrastructure"
    Environment = "Lab"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "http_ipv4" {
  security_group_id = aws_security_group.acsm.id

  cidr_ipv4   = "0.0.0.0/0"
  from_port   = 80
  ip_protocol = "tcp"
  to_port     = 80
}

resource "aws_vpc_security_group_ingress_rule" "https_ipv4" {
  security_group_id = aws_security_group.acsm.id

  cidr_ipv4   = "0.0.0.0/0"
  from_port   = 443
  ip_protocol = "tcp"
  to_port     = 443
}

resource "aws_vpc_security_group_ingress_rule" "ssh_ipv4" {
  security_group_id = aws_security_group.acsm.id

  cidr_ipv4   = var.ssh_cidr_ipv4
  from_port   = 22
  ip_protocol = "tcp"
  to_port     = 22
}

resource "aws_vpc_security_group_ingress_rule" "ssh_ipv6" {
  security_group_id = aws_security_group.acsm.id

  cidr_ipv6   = var.ssh_cidr_ipv6
  from_port   = 22
  ip_protocol = "tcp"
  to_port     = 22
}

resource "aws_vpc_security_group_egress_rule" "all_ipv4" {
  security_group_id = aws_security_group.acsm.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"
}
