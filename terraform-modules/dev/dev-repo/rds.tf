variable "db_engine" {
  description = "Database engine (postgres or mysql)"
  type        = string
  default     = "postgres"
}

variable "db_name" {
  description = "Initial database name"
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "Master database username"
  type        = string
  default     = "dbadmin"
}

# Single-AZ RDS Instance (Cost-Optimized for Dev with Automated Backups)
resource "aws_db_instance" "dev" {
  identifier                  = "dev-postgres"
  engine                      = var.db_engine
  engine_version              = "16.3"
  instance_class              = "db.t4g.micro"
  allocated_storage           = 20
  max_allocated_storage       = 50
  storage_type                = "gp3"
  db_name                     = var.db_name
  username                    = var.db_username
  manage_master_user_password = true
  multi_az                    = false
  publicly_accessible         = false
  db_subnet_group_name        = data.terraform_remote_state.platform.outputs.db_subnet_group_name
  vpc_security_group_ids      = [data.terraform_remote_state.platform.outputs.rds_security_group_id]
  backup_retention_period     = 7
  skip_final_snapshot         = true

  tags = merge(local.common_tags, {
    Name = "dev-postgres"
  })
}

output "rds_endpoint" {
  description = "Private RDS hostname for application connection"
  value       = aws_db_instance.dev.address
}

output "rds_secret_arn" {
  description = "Secrets Manager ARN containing the auto-managed DB credentials"
  value       = aws_db_instance.dev.master_user_secret[0].secret_arn
}