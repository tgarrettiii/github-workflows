variable "service_name" {
  description = "Name of this microservice (used for resource naming & tagging)"
  type        = string
  default     = "hello-aws"
}

variable "container_port" {
  description = "Port the Quarkus application listens on inside the container"
  type        = number
  default     = 8080
}

variable "health_check_path" {
  description = "HTTP endpoint path for ALB target group health checks"
  type        = string
  default     = "/hello" # Change to "/q/health" if quarkus-smallrye-health is installed
}

variable "route_paths" {
  description = "URL paths routed from the shared ALB to this microservice"
  type        = list(string)
  default     = ["/*"] # Change to ["/api/orders/*"] when adding multiple services
}

variable "listener_priority" {
  description = "Unique ALB listener rule priority (1-50000; lower numbers evaluate first)"
  type        = number
  default     = 100
}

# 1. Target Group (owned by this microservice on port 8080)
resource "aws_lb_target_group" "service" {
  name        = "dev-${var.service_name}-tg"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = data.terraform_remote_state.platform.outputs.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200-399"
  }

  tags = merge(local.common_tags, {
    Service = var.service_name
  })
}

# 2. ALB Listener Rule (attaches this microservice's route to the shared ALB)
resource "aws_lb_listener_rule" "service" {
  listener_arn = data.terraform_remote_state.platform.outputs.alb_http_listener_arn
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

  tags = merge(local.common_tags, {
    Service = var.service_name
  })
}

# 3. Fargate Task Definition (Quarkus on Port 8080 + RDS Secrets Manager Injection)
resource "aws_ecs_task_definition" "service" {
  family                   = "dev-${var.service_name}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = data.terraform_remote_state.platform.outputs.ecs_execution_role_arn

  container_definitions = jsonencode([
    {
      name      = var.service_name
      image     = "${data.terraform_remote_state.platform.outputs.ecr_repository_url}:latest"
      essential = true
      portMappings = [
        {
          containerPort = var.container_port
          hostPort      = var.container_port
          protocol      = "tcp"
        }
      ]
      environment = [
        {
          name  = "DB_HOST"
          value = aws_db_instance.dev.address
        },
        {
          name  = "DB_PORT"
          value = "5432"
        },
        {
          name  = "DB_NAME"
          value = aws_db_instance.dev.db_name
        }
      ]
      secrets = [
        {
          name      = "DB_USER"
          valueFrom = "${aws_db_instance.dev.master_user_secret[0].secret_arn}:username::"
        },
        {
          name      = "DB_PASSWORD"
          valueFrom = "${aws_db_instance.dev.master_user_secret[0].secret_arn}:password::"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = data.terraform_remote_state.platform.outputs.ecs_log_group_name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = var.service_name
        }
      }
    }
  ])

  tags = merge(local.common_tags, {
    Service = var.service_name
  })
}

# 4. ECS Service (runs in Private App Subnets with platform-managed SG)
resource "aws_ecs_service" "service" {
  name            = "dev-service"
  cluster         = data.terraform_remote_state.platform.outputs.ecs_cluster_id
  task_definition = aws_ecs_task_definition.service.arn
  desired_count   = 1
  launch_type     = "FARGATE"
  propagate_tags  = "SERVICE"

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

  depends_on = [aws_lb_listener_rule.service]

  tags = merge(local.common_tags, {
    Service = var.service_name
  })
}