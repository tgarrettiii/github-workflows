terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-596144666371-596144666371-us-west-2-an"
    key          = "dev-app/terraform.tfstate"
    region       = "us-west-2"
    encrypt      = true
    use_lockfile = true
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

provider "aws" {
  region = var.aws_region

  # Uncomment when developers or dev CI/CD assume the guardrail role:
  # assume_role {
  #   role_arn     = "arn:aws:iam::596144666371:role/dev-app-terraform-deployer"
  #   session_name = "dev-app-terraform"
  # }
}
