resource "aws_db_instance" "main" {
  count = var.create_database ? 1 : 0

  identifier                  = "${local.name_prefix}-db"
  engine                      = "postgres"
  engine_version              = "16.3"
  instance_class              = var.environment == "prod" ? "db.t4g.small" : "db.t4g.micro"
  allocated_storage           = 20
  max_allocated_storage       = var.environment == "prod" ? 200 : 50
  storage_type                = "gp3"
  db_name                     = var.db_name
  username                    = "dbadmin"
  manage_master_user_password = true
  multi_az                    = var.environment == "prod"
  publicly_accessible         = false
  db_subnet_group_name        = data.terraform_remote_state.platform.outputs.db_subnet_group_name
  vpc_security_group_ids      = [data.terraform_remote_state.platform.outputs.rds_security_group_id]
  backup_retention_period     = var.environment == "prod" ? 14 : 7
  skip_final_snapshot         = var.environment != "prod"
  final_snapshot_identifier   = var.environment == "prod" ? "${local.name_prefix}-final-snapshot" : null

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-db"
  })
}

output "rds_endpoint" {
  value = var.create_database ? aws_db_instance.main[0].address : null
}
