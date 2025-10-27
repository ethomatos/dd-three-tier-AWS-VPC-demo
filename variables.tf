variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "development"
}

variable "instance_count" {
  description = "Number of EC2 instances to create"
  type        = number
  default     = 9
}

variable "instance_type" {
  description = "EC2 instance type (free tier eligible)"
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t2.micro", "t3.micro", "t2.small", "t3.small"], var.instance_type)
    error_message = "Instance type must be t2.micro, t3.micro, t2.small, or t3.small."
  }
}

variable "instance_name_prefix" {
  description = "Prefix for instance names"
  type        = string
  default     = "server"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "my_ip" {
  description = "Your public IP address for SSH access (leave empty to auto-detect)"
  type        = string
  default     = "" # Empty = auto-detect current IP
}

variable "key_name" {
  description = "AWS EC2 Key Pair name for SSH access to bastion"
  type        = string
  default     = "my key pair"
}

# Note: internal_key_name is now managed by the aws_key_pair.bastion_internal resource
# No longer a variable, it's dynamically created by Terraform

# Hospital VPCs Configuration - Simulating On-Premise Hospital Locations
variable "hospital_campus_cidr" {
  description = "CIDR block for Hospital Campus VPC"
  type        = string
  default     = "10.201.0.0/16"
}

variable "hospital_clinic_cidr" {
  description = "CIDR block for Hospital Clinic VPC"
  type        = string
  default     = "10.202.0.0/16"
}

# Datadog Configuration
variable "datadog_api_key" {
  description = "Datadog API key for agent installation"
  type        = string
  sensitive   = true
  # No default - must be provided in terraform.tfvars
}

variable "datadog_site" {
  description = "Datadog site (e.g., datadoghq.com)"
  type        = string
  default     = "datadoghq.com"
}

variable "datadog_env" {
  description = "Datadog environment tag"
  type        = string
  default     = "hss"
}

variable "datadog_app_key" {
  description = "Datadog Application key for Terraform provider (managing Datadog resources)"
  type        = string
  sensitive   = true
}

