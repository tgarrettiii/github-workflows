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

# 4. HTTP Listener (Port 80 -> Default 404 until microservice listener rules match)
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.dev.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "404: No matching service route"
      status_code  = "404"
    }
  }
}

# 5. Route 53 Alias Record pointing app.dev.internal to the ALB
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

# 6. Outputs for Testing & Developer Project Repo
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