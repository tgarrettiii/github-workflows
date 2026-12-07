output "api_endpoint" {
  description = "Base HTTPS endpoint URL of the API Gateway"
  value       = aws_apigatewayv2_api.http_api.api_endpoint
}

output "lambda_function_name" {
  description = "Name of the deployed Lambda function"
  value       = aws_lambda_function.this.function_name
}
