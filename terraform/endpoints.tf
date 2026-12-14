# ---------- S3 gateway endpoint (free) ----------
# A private side door from the private subnets to S3 only. Amazon Linux package
# repositories are hosted on S3, so private servers can install software without a NAT gateway.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.eu-north-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = { Name = "wk-s3-endpoint" }
}

# ---------- EC2 Instance Connect Endpoint (no extra cost) ----------
# Lets YOU SSH into private servers through AWS, without a bastion host or public IPs.
resource "aws_security_group" "eic" {
  name        = "wk-eic-endpoint"
  description = "EC2 Instance Connect Endpoint: SSH out to servers in the VPC only"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "wk-eic-endpoint" }
}

resource "aws_vpc_security_group_egress_rule" "eic_ssh" {
  security_group_id = aws_security_group.eic.id
  description       = "SSH to instances inside the VPC"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = local.vpc_cidr
}

resource "aws_ec2_instance_connect_endpoint" "main" {
  subnet_id          = aws_subnet.private[0].id
  security_group_ids = [aws_security_group.eic.id]

  tags = { Name = "wk-eic" }
}
