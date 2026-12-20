variable "environment" {
  description = "Target deployment environment (dev, qa, or prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "Environment must be one of: dev, qa, prod."
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "domain_name" {
  description = "Internal domain name for Route 53 Private Hosted Zone"
  type        = string
  default     = "internal"
}

variable "alert_email" {
  description = "Email address for CloudWatch infrastructure and service alerts"
  type        = string
  default     = "" # Leave blank to skip email subscription until ready
}

locals {
  name_prefix  = var.environment
  app_hostname = format("app.%s.%s", var.environment, var.domain_name)

  common_tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}