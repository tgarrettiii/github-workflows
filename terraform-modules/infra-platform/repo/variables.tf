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
  description = "Unique microservice name (passed automatically from GitHub repo name)"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "container_port" {
  description = "Port the application listens on inside the container"
  type        = number
  default     = 8080
}

variable "health_check_path" {
  description = "HTTP endpoint path for ALB health checks"
  type        = string
  default     = "/q/health"
}

variable "route_paths" {
  description = "URL path patterns routed from the shared ALB to this service"
  type        = list(string)
  default     = ["/*"]
}

variable "listener_priority" {
  description = "Unique ALB listener rule priority (1-50000; must be unique per service)"
  type        = number
  default     = 100
}

variable "create_database" {
  description = "Set to false if this microservice does not need its own RDS instance"
  type        = bool
  default     = true
}

variable "db_name" {
  description = "Initial PostgreSQL database name (alphanumeric only, no hyphens)"
  type        = string
  default     = "appdb"
}

variable "alert_email" {
  description = "Email address for CloudWatch infrastructure and service alerts"
  type        = string
  default     = "" # Leave blank to skip email subscription until ready
}

locals {
  name_prefix = "${var.environment}-${var.service_name}"

  common_tags = {
    Environment = var.environment
    Service     = var.service_name
    ManagedBy   = "terraform"
  }
}
