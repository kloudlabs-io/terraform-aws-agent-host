# Sustained memory pressure, from the CloudWatch agent's mem_used_percent.
# The agent must run on the host and publish that metric with the
# InstanceId dimension; this module doesn't install it.
resource "aws_cloudwatch_metric_alarm" "memory" {
  count = var.enable_memory_alarm ? 1 : 0

  alarm_name          = "${var.name}-memory-high"
  alarm_description   = "${local.display_name} memory above ${var.memory_alarm_threshold}% for 15 minutes"
  namespace           = "CWAgent"
  metric_name         = "mem_used_percent"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.memory_alarm_threshold
  treat_missing_data  = "missing"

  dimensions = {
    InstanceId = aws_instance.this.id
  }

  alarm_actions = var.alarm_topic_arn == null ? [] : [var.alarm_topic_arn]
  ok_actions    = var.alarm_topic_arn == null ? [] : [var.alarm_topic_arn]

  tags = var.tags
}
