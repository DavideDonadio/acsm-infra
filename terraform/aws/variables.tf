variable "aws_region" {
  description = "AWS region where resources are deployed."
  type        = string
  default     = "eu-north-1"
}

variable "aws_profile" {
  description = "AWS CLI profile for local runs"
  type        = string
  default     = null
}

variable "project_name" {
  description = "Project tag applied to resources."
  type        = string
  default     = "ACSM-Infrastructure"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "Lab"
}

variable "vpc_id" {
  description = "VPC ID for the ACSM security group."
  type        = string
}

variable "subnet_id" {
  description = "Subnet ID where the EC2 instance is launched."
  type        = string
}

variable "ami_id" {
  description = "AMI ID for the EC2 instance (Ubuntu 24.04 ARM64)."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t4g.small"
}

variable "key_name" {
  description = "EC2 SSH key pair name."
  type        = string
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB."
  type        = number
  default     = 20
}

variable "ssh_cidr_ipv4" {
  description = "Allowed IPv4 CIDR block for SSH (port 22)."
  type        = string
}

variable "ssh_cidr_ipv6" {
  description = "Allowed IPv6 CIDR block for SSH (port 22)."
  type        = string
}
