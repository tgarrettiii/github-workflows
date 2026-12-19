# CloudWatch Log Group for container stdout/stderr
resource "aws_cloudwatch_log_group" "dev_ecs" {
  name              = "/ecs/dev-task"
  retention_in_days = 7

  tags = merge(local.common_tags, {
    Name = "dev-ecs-logs"
  })
}

# ECS Cluster
resource "aws_ecs_cluster" "dev_cluster" {
  name = "dev-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = local.common_tags
}

# IAM Execution Role (lets Fargate pull from ECR & write logs)
resource "aws_iam_role" "ecs_task_execution_role" {
  name = "dev-ecs-task-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = format("%s.%s", "ecs-tasks", "amazonaws.com")
        }
      }
    ]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_role_policy" {
  role       = aws_iam_role.ecs_task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Allow ECS Task Execution Role to read RDS-managed Secrets Manager credentials
resource "aws_iam_role_policy" "ecs_secrets_access" {
  name = "dev-ecs-secrets-access"
  role = aws_iam_role.ecs_task_execution_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:rds!*"
      }
    ]
  })
}

output "ecs_cluster_id" {
  value = aws_ecs_cluster.dev_cluster.id
}

output "ecs_execution_role_arn" {
  value = aws_iam_role.ecs_task_execution_role.arn
}

output "ecs_log_group_name" {
  value = aws_cloudwatch_log_group.dev_ecs.name
}