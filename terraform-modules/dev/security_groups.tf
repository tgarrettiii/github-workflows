
# ECS Microservice Security Group (in Platform Repo)
resource "aws_security_group" "ecs_tasks" {
  name        = "dev-ecs-tasks-sg"
  description = "Allow inbound traffic to ECS tasks strictly from ALB"
  vpc_id      = aws_vpc.dev.id

  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  ingress {
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "dev-ecs-tasks-sg"
  })
}

# RDS Database Security Group (in Platform Repo)
resource "aws_security_group" "rds" {
  name        = "dev-rds-sg"
  description = "Allow database access strictly from ECS tasks"
  vpc_id      = aws_vpc.dev.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_tasks.id]
  }

  tags = merge(local.common_tags, {
    Name = "dev-rds-sg"
  })
}

# Export Security Group IDs to the Developer Repo
output "ecs_tasks_security_group_id" {
  value = aws_security_group.ecs_tasks.id
}

output "rds_security_group_id" {
  value = aws_security_group.rds.id
}