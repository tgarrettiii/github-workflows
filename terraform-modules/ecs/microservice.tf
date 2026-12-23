# ------------------------------------------------------------------------------
# 1. Amazon ECR Repository & Lifecycle Policy
# ------------------------------------------------------------------------------
resource "aws_ecr_repository" "service" {
  name                 = "${var.environment}_${var.service_name}"
  image_tag_mutability = "MUTABLE"
  force_delete         = var.environment != "prod"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = local.common_tags
}

resource "aws_ecr_lifecycle_policy" "service" {
  repository = aws_ecr_repository.service.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 10 images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 2. ALB Target Group & Listener Rule
# ------------------------------------------------------------------------------
resource "aws_lb_target_group" "service" {
  name                 = substr("${local.name_prefix}-tg", 0, 32)
  port                 = var.container_port
  protocol             = "HTTP"
  vpc_id               = data.terraform_remote_state.platform.outputs.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    enabled             = true
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 15
    matcher             = "200-299"
  }

  tags = local.common_tags
}

resource "aws_lb_listener_rule" "service" {
  listener_arn = data.terraform_remote_state.platform.outputs.alb_listener_arn
  priority     = var.listener_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.service.arn
  }

  condition {
    path_pattern {
      values = var.route_paths
    }
  }

  tags = local.common_tags
}

# ------------------------------------------------------------------------------
# 3. ECS Fargate Task Definition & Service
# ------------------------------------------------------------------------------
locals {
  base_env_vars = [
    { name = "ENVIRONMENT", value = var.environment },
    { name = "SERVICE_NAME", value = var.service_name },
    { name = "QUARKUS_HTTP_PORT", value = tostring(var.container_port) }
  ]

  db_env_vars = var.create_database ? [
    { name = "DB_HOST", value = aws_db_instance.main[0].address },
    { name = "DB_PORT", value = tostring(aws_db_instance.main[0].port) },
    { name = "DB_NAME", value = aws_db_instance.main[0].db_name },
    { name = "DB_USER", value = aws_db_instance.main[0].username },
    { name = "DB_SECRET_ARN", value = aws_db_instance.main[0].master_user_secret[0].secret_arn }
  ] : []
}

resource "aws_ecs_task_definition" "service" {
  family                   = local.name_prefix
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.environment == "prod" ? "512" : "256"
  memory                   = var.environment == "prod" ? "1024" : "512"
  execution_role_arn       = data.terraform_remote_state.platform.outputs.ecs_task_execution_role_arn
  task_role_arn            = data.terraform_remote_state.platform.outputs.ecs_task_role_arn

  container_definitions = jsonencode([
    {
      name      = var.service_name
      image     = "${aws_ecr_repository.service.repository_url}:latest"
      essential = true

      portMappings = [
        {
          containerPort = var.container_port
          protocol      = "tcp"
        }
      ]

      environment = concat(local.base_env_vars, local.db_env_vars)

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = data.terraform_remote_state.platform.outputs.cloudwatch_log_group_name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = var.service_name
        }
      }
    }
  ])

  tags = local.common_tags
}

resource "aws_ecs_service" "service" {
  name            = "${local.name_prefix}-service"
  cluster         = data.terraform_remote_state.platform.outputs.ecs_cluster_id
  task_definition = aws_ecs_task_definition.service.arn
  desired_count   = var.environment == "prod" ? 2 : 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = data.terraform_remote_state.platform.outputs.private_app_subnet_ids
    security_groups  = [data.terraform_remote_state.platform.outputs.ecs_tasks_security_group_id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.service.arn
    container_name   = var.service_name
    container_port   = var.container_port
  }

  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }

  depends_on = [aws_lb_listener_rule.service]

  tags = local.common_tags
}

# ------------------------------------------------------------------------------
# 4. Application Auto Scaling (CPU & Memory)
# ------------------------------------------------------------------------------
resource "aws_appautoscaling_target" "ecs_target" {
  max_capacity       = var.environment == "prod" ? 6 : 2
  min_capacity       = var.environment == "prod" ? 2 : 1
  resource_id        = "service/${data.terraform_remote_state.platform.outputs.ecs_cluster_name}/${aws_ecs_service.service.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "cpu" {
  name               = "${local.name_prefix}-cpu-scaling"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.ecs_target.resource_id
  scalable_dimension = aws_appautoscaling_target.ecs_target.scalable_dimension
  service_namespace  = aws_appautoscaling_target.ecs_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value       = 70.0
    scale_in_cooldown  = 60
    scale_out_cooldown = 60
  }
}

resource "aws_appautoscaling_policy" "memory" {
  name               = "${local.name_prefix}-memory-scaling"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.ecs_target.resource_id
  scalable_dimension = aws_appautoscaling_target.ecs_target.scalable_dimension
  service_namespace  = aws_appautoscaling_target.ecs_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageMemoryUtilization"
    }
    target_value       = 75.0
    scale_in_cooldown  = 60
    scale_out_cooldown = 60
  }
}

# ------------------------------------------------------------------------------
# 5. Outputs
# ------------------------------------------------------------------------------
output "ecr_repository_url" {
  description = "ECR repository URL for this microservice"
  value       = aws_ecr_repository.service.repository_url
}

output "ecs_service_name" {
  description = "ECS Fargate service name"
  value       = aws_ecs_service.service.name
}
