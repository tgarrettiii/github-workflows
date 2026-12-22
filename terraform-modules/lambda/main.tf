module "lambda_api" {
  source = "git::https://github.com"

  environment  = var.environment
  service_name = var.service_name
  route_prefix = var.route_prefix
  memory_size  = var.memory_size
  timeout      = var.timeout
}

output "api_endpoint" {
  description = "Live API Gateway endpoint URL"
  value       = module.lambda_api.api_endpoint
}

output "function_name" {
  description = "AWS Lambda function name"
  value       = module.lambda_api.function_name
}
