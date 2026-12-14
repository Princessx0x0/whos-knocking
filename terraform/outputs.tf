output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "flow_logs_bucket" {
  value = aws_s3_bucket.flow_logs.bucket
}

output "eic_endpoint_id" {
  value = aws_ec2_instance_connect_endpoint.main.id
}

output "db_endpoint" {
  value = aws_db_instance.main.address
}

output "db_admin_secret_arn" {
  value = aws_db_instance.main.master_user_secret[0].secret_arn
}

output "api_instance_id" {
  value = aws_instance.api.id
}

output "frontend_url" {
  value = "http://${aws_instance.frontend.public_ip}"
}
