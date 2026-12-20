# 1. SNS Topic for Environment Alerts
resource "aws_sns_topic" "alerts" {
  name = "${var.environment}-platform-alerts"

  tags = merge(local.common_tags, {
    Name = "${var.environment}-platform-alerts"
  })
}

# Optional Email Subscription (AWS sends a one-time confirmation email after apply)
resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# 2. ALB-Level 5XX Error Alarm
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${var.environment}-alb-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HTTPCode_ELB_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 5
  alarm_description   = "ALB is returning 5XX errors in ${var.environment}"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Export ALB suffix and SNS Topic ARN for microservice alarms
output "alerts_sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "alb_arn_suffix" {
  value = aws_lb.main.arn_suffix
}
