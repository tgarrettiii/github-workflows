terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-596144666371-596144666371-us-west-2-an"
    region       = "us-west-2"
    encrypt      = true
    use_lockfile = true
    # key passed dynamically via -backend-config="key=<env>-lambda/<service_name>.tfstate"
  }
}

provider "aws" {
  region = var.aws_region
}
