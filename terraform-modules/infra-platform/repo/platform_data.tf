data "terraform_remote_state" "platform" {
  backend = "s3"

  config = {
    bucket = "tfstate-596144666371-596144666371-us-west-2-an"
    key    = "platform/${var.environment}.tfstate"
    region = var.aws_region
  }
}
