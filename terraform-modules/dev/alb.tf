variable "domain_name" {
  description = "Internal domain name for the Route 53 Private Hosted Zone"
  type        = string
  default     = "dev.internal"
}

locals {
  app_hostname = format("app.%s", var.domain_name)
}

# 1. Create Route 53 Private Hosted Zone attached to Dev VPC
resource "aws_route53_zone" "main" {
  name = var.domain_name

  vpc {
    vpc_id = aws_vpc.dev.id
  }

  tags = merge(local.common_tags, {
    Name = "dev-private-zone"
  })
}

# 2. Security Group for the ALB
resource "aws_security_group" "alb_sg" {
  name        = "dev-alb-sg"
  description = "Allow HTTP inbound traffic to ALB"
  vpc_id      = aws_vpc.dev.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "dev-alb-sg"
  })
}

# 3. Application Load Balancer
resource "aws_lb" "dev" {
  name               = "dev-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = aws_subnet.public[*].id

  tags = merge(local.common_tags, {
    Name = "dev-alb"
  })
}

# 4. Target Group (target_type = "ip" is required for Fargate awsvpc)
resource "aws_lb_target_group" "dev_web" {
  name        = "dev-web-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = aws_vpc.dev.id
  target_type = "ip"

  health_check {
    enabled             = true
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200-399"
  }

  tags = merge(local.common_tags, {
    Name = "dev-web-tg"
  })
}

# 5. HTTP Listener (Port 80 -> Forwards to Fargate Target Group)
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.dev.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_web.arn
  }
}

# 6. Route 53 Alias Record pointing app.dev.internal to the ALB
resource "aws_route53_record" "dev_alb" {
  zone_id = aws_route53_zone.main.zone_id
  name    = local.app_hostname
  type    = "A"

  alias {
    name                   = aws_lb.dev.dns_name
    zone_id                = aws_lb.dev.zone_id
    evaluate_target_health = true
  }
}

# 7. Outputs
output "private_app_hostname" {
  description = "Internal Route 53 DNS name (resolves inside VPC)"
  value       = local.app_hostname
}

output "alb_dns_url" {
  description = "Direct HTTP URL for testing from outside the VPC"
  value       = format("http://%s", aws_lb.dev.dns_name)
}

output "alb_security_group_id" {
  value = aws_security_group.alb_sg.id
}

output "alb_http_listener_arn" {
  value = aws_lb_listener.http.arn
}

output "dev_web_target_group_arn" {
  value = aws_lb_target_group.dev_web.arn
}