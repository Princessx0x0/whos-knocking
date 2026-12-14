# ---------- Phase 4: an email when rejected traffic spikes ----------
# Flow logs in S3 are great for analysis later, but CloudWatch can't watch S3 files.
# So we send a SECOND copy, rejected traffic only, to CloudWatch Logs,
# count the REJECT lines, and alarm on the count.

variable "alert_email" {
  description = "Where alarm emails go. Set it in terraform.tfvars (gitignored), not in code."
  type        = string
}

variable "reject_alarm_threshold" {
  description = "Rejected connections per 5 minutes before we email you. Tune after watching the graph."
  type        = number
  default     = 200
}

# Where the second copy of the flow logs lands. Short retention keeps it cheap:
# the long-term copy is in S3.
resource "aws_cloudwatch_log_group" "flow_rejects" {
  name              = "/whos-knocking/vpc-flow-rejects"
  retention_in_days = 3
}

# The flow logs service needs permission to write into CloudWatch Logs.
# Least privilege again: only the log actions it needs, only on this log group.
resource "aws_iam_role" "flow_logs_to_cw" {
  name = "wk-flow-logs-to-cloudwatch"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

resource "aws_iam_role_policy" "flow_logs_to_cw" {
  name = "write-flow-rejects"
  role = aws_iam_role.flow_logs_to_cw.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogStreams",
      ]
      Resource = "${aws_cloudwatch_log_group.flow_rejects.arn}:*"
    }]
  })
}

resource "aws_flow_log" "rejects_to_cw" {
  vpc_id                   = aws_vpc.main.id
  traffic_type             = "REJECT" # only the blocked knocks
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.flow_rejects.arn
  iam_role_arn             = aws_iam_role.flow_logs_to_cw.arn
  max_aggregation_interval = 60

  tags = { Name = "wk-flow-log-rejects" }
}

# Turn each REJECT line into a "+1" on a metric.
# Default flow log format has 14 space-separated fields; action is the 13th.
resource "aws_cloudwatch_log_metric_filter" "rejects" {
  name           = "wk-rejected-connections"
  log_group_name = aws_cloudwatch_log_group.flow_rejects.name
  pattern        = "[version, account, eni, srcaddr, dstaddr, srcport, dstport, protocol, packets, bytes, start, end, action=\"REJECT\", status]"

  metric_transformation {
    name      = "RejectedConnections"
    namespace = "WhosKnocking"
    value     = "1"
  }
}

# ---------- The alert: SNS topic + email ----------
resource "aws_sns_topic" "alerts" {
  name = "wk-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email # AWS emails you a confirmation link first
}

resource "aws_cloudwatch_metric_alarm" "reject_spike" {
  alarm_name          = "wk-rejected-traffic-spike"
  alarm_description   = "More rejected connections than usual in 5 minutes: someone is knocking hard."
  namespace           = "WhosKnocking"
  metric_name         = "RejectedConnections"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.reject_alarm_threshold
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}
