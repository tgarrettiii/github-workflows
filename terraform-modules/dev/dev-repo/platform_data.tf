data "terraform_remote_state" "platform" {
  backend = "s3"

  config = {
    bucket = "tfstate-596144666371-596144666371-us-west-2-an"
    key    = "ecs-dev/ecr-dev.tfstate"
    region = "us-west-2"
  }
}

locals {
  common_tags = {
    Environment = "dev"
    ManagedBy   = "terraform"
    Owner       = "app-team"
  }
}