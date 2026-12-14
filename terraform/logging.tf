data "aws_caller_identity" "current" {}

# ---------- S3 bucket: the CCTV archive ----------
resource "aws_s3_bucket" "flow_logs" {
  # Bucket names are global across all of AWS, so we add your account number to make it unique.
  bucket = "wk-flow-logs-${data.aws_caller_identity.current.account_id}"

  # Lab setting: lets `terraform destroy` delete the bucket even with logs in it.
  # In a real company you would NOT do this for audit logs.
  force_destroy = true

  tags = { Name = "wk-flow-logs" }
}

# Nobody on the internet can read this bucket, whatever a future policy says.
resource "aws_s3_bucket_public_access_block" "flow_logs" {
  bucket                  = aws_s3_bucket.flow_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Delete logs after 30 days so storage never quietly grows.
resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id

  rule {
    id     = "expire-30-days"
    status = "Enabled"
    filter {}

    expiration {
      days = 30
    }
  }
}

# ---------- VPC flow logs: the CCTV itself ----------
resource "aws_flow_log" "vpc" {
  vpc_id                   = aws_vpc.main.id
  traffic_type             = "ALL" # accepted AND rejected connections
  log_destination_type     = "s3"
  log_destination          = aws_s3_bucket.flow_logs.arn
  max_aggregation_interval = 60 # seconds; the shortest option

  destination_options {
    file_format                = "parquet" # columnar format BigQuery loads easily
    hive_compatible_partitions = true
    per_hour_partition         = true
  }

  tags = { Name = "wk-flow-log" }
}
