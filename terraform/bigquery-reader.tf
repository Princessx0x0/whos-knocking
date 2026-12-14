# ---------- Phase 5: a read-only identity for BigQuery Data Transfer Service ----------
# GCP can't assume an AWS role here, so DTS needs an access key.
# Least privilege: it can list and read THIS bucket only. Nothing else in the account.
# The access key itself is made with the CLI, NOT Terraform, so the secret never lands in tfstate.
# Delete the key (and this file) as soon as the transfer is done.

resource "aws_iam_user" "bigquery_reader" {
  name = "wk-bigquery-reader"
}

resource "aws_iam_user_policy" "bigquery_reader" {
  name = "read-flow-logs-bucket-only"
  user = aws_iam_user.bigquery_reader.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListThisBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = aws_s3_bucket.flow_logs.arn
      },
      {
        Sid      = "ReadObjectsInThisBucket"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.flow_logs.arn}/*"
      }
    ]
  })
}
