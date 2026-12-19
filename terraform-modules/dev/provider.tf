terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-596144666371-596144666371-us-west-2-an" # Replace with your existing S3 bucket
    key          = "ecs-dev/ecr-dev.tfstate"        # State file path inside the bucket
    region       = "us-west-2"                       # Region where your S3 bucket lives
    use_lockfile = true                              # Native S3 state locking (Terraform 1.10+)
  }
}

variable "aws_region" {
  description = "AWS region for the dev environment"
  type        = string
  default     = "us-west-2"
}

provider "aws" {
  region = var.aws_region # Match your preferred deployment region
}