variable "environment" {
  description = "Target deployment environment (dev, qa, or prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "Environment must be one of: dev, qa, prod."
  }
}

variable "service_name" {
  description = "Unique Lambda microservice name"
  type        = string
  default     = "__SERVICE_NAME__"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "route_prefix" {
  description = "API Gateway HTTP route prefix"
  type        = string
  default     = "__ROUTE_PREFIX__"
}

variable "memory_size" {
  description = "Lambda memory allocation in MB"
  type        = number
  default     = __MEMORY_SIZE__
}

variable "timeout" {
  description = "Lambda execution timeout in seconds"
  type        = number
  default     = 30
}
