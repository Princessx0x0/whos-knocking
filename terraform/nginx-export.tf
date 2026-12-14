# ---------- Phase 5 prep: let the frontend copy its nginx logs to S3 ----------
# Flow logs know WHO knocked and on which PORT. Only nginx knows WHAT they asked for
# (/.git/config, /backup.sql.zip ...). So we ship nginx's logs to the same bucket.
#
# Least privilege: the frontend may ONLY upload, and ONLY into the nginx/ folder.
# It can't read, list or delete anything, so a hijacked frontend can't tamper with the flow logs.

resource "aws_iam_role" "frontend" {
  name = "wk-frontend"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "frontend_upload_nginx_logs" {
  name = "upload-nginx-logs-only"
  role = aws_iam_role.frontend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "${aws_s3_bucket.flow_logs.arn}/nginx/*"
    }]
  })
}

# EC2 can't hold a role directly; it wears an "instance profile" that contains the role.
resource "aws_iam_instance_profile" "frontend" {
  name = "wk-frontend"
  role = aws_iam_role.frontend.name
}
