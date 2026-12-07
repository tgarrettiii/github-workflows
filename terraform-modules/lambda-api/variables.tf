variable "service_name" {
  description = "Unique name of the microservice (used for Lambda, IAM role, and API Gateway)"
  type        = string
}

variable "runtime" {
  description = "AWS Lambda runtime (e.g., java21, dotnet8)"
  type        = string
  default     = "java21"
}

variable "handler" {
  description = "Lambda entrypoint handler"
  type        = string
  default     = "io.quarkus.amazon.lambda.runtime.QuarkusStreamHandler::handleRequest"
}

variable "zip_path" {
  description = "Path to the compiled Lambda deployment zip"
  type        = string
  default     = "target/function.zip"
}

variable "memory_size" {
  description = "Lambda memory allocation in MB"
  type        = number
  default     = 512
}

variable "timeout" {
  description = "Lambda timeout in seconds"
  type        = number
  default     = 15
}

variable "route_key" {
  description = "API Gateway route (e.g., GET /hello)"
  type        = string
  default     = "GET /hello"
}
