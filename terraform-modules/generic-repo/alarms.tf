# 1. Alarm when 0 healthy Fargate tasks are serving traffic
resource "aws_cloudwatch_metric_alarm" "unhealthy_targets" {
  alarm_name          = "${local.name_prefix}-no-healthy-targets"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Minimum"
  threshold           = 1
  alarm_description   = "CRITICAL: ${var.service_name} has 0 healthy targets in ${var.environment}"
  treat_missing_data  = "breaching"

  dimensions = {
    TargetGroup  = aws_lb_target_group.service.arn_suffix
    LoadBalancer = data.terraform_remote_state.platform.outputs.alb_arn_suffix
  }

  alarm_actions = [data.terraform_remote_state.platform.outputs.alerts_sns_topic_arn]
  ok_actions    = [data.terraform_remote_state.platform.outputs.alerts_sns_topic_arn]

  tags = local.common_tags
}

# 2. RDS High CPU Alarm (only created when create_database = true)
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  count = var.create_database ? 1 : 0

  alarm_name          = "${local.name_prefix}-rds-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "RDS CPU above 80% for 15 minutes on ${local.name_prefix}-db"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main[0].identifier
  }

  alarm_actions = [data.terraform_remote_state.platform.outputs.alerts_sns_topic_arn]
  ok_actions    = [data.terraform_remote_state.platform.outputs.alerts_sns_topic_arn]

  tags = local.common_tags
}

# 3. RDS Low Free Storage Alarm (< 2 GB remaining)
resource "aws_cloudwatch_metric_alarm" "rds_storage" {
  count = var.create_database ? 1 : 0

  alarm_name          = "${local.name_prefix}-rds-low-storage"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 2147483648 # 2 GB in bytes
  alarm_description   = "RDS free storage below 2 GB on ${local.name_prefix}-db"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main[0].identifier
  }

  alarm_actions = [data.terraform_remote_state.platform.outputs.alerts_sns_topic_arn]

  tags = local.common_tags
}
