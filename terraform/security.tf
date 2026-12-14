# The security group chain: internet -> frontend -> API -> database.
# Each tier only accepts traffic from the tier in front of it, and from the
# EC2 Instance Connect Endpoint for SSH (that's you, doing admin).

locals {
  api_port = 8080
  db_port  = 5432
}

# ---------- Frontend (public subnet) ----------
resource "aws_security_group" "frontend" {
  name        = "wk-frontend"
  description = "Frontend: web from the internet, SSH from Instance Connect only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "wk-frontend" }
}

resource "aws_vpc_security_group_ingress_rule" "frontend_http" {
  security_group_id = aws_security_group.frontend.id
  description       = "HTTP from anyone (this is the honeypot door)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "frontend_ssh" {
  security_group_id            = aws_security_group.frontend.id
  description                  = "SSH only via EC2 Instance Connect Endpoint"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = aws_security_group.eic.id
}

resource "aws_vpc_security_group_egress_rule" "frontend_to_api" {
  security_group_id            = aws_security_group.frontend.id
  description                  = "Forward requests to the API"
  ip_protocol                  = "tcp"
  from_port                    = local.api_port
  to_port                      = local.api_port
  referenced_security_group_id = aws_security_group.api.id
}

resource "aws_vpc_security_group_egress_rule" "frontend_http_out" {
  security_group_id = aws_security_group.frontend.id
  description       = "Package installs"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "frontend_https_out" {
  security_group_id = aws_security_group.frontend.id
  description       = "Package installs"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- API (private subnet) ----------
resource "aws_security_group" "api" {
  name        = "wk-api"
  description = "API: only the frontend may call it"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "wk-api" }
}

resource "aws_vpc_security_group_ingress_rule" "api_from_frontend" {
  security_group_id            = aws_security_group.api.id
  description                  = "Requests from the frontend only"
  ip_protocol                  = "tcp"
  from_port                    = local.api_port
  to_port                      = local.api_port
  referenced_security_group_id = aws_security_group.frontend.id
}

resource "aws_vpc_security_group_ingress_rule" "api_ssh" {
  security_group_id            = aws_security_group.api.id
  description                  = "SSH only via EC2 Instance Connect Endpoint"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = aws_security_group.eic.id
}

resource "aws_vpc_security_group_egress_rule" "api_to_db" {
  security_group_id            = aws_security_group.api.id
  description                  = "Queries to the database"
  ip_protocol                  = "tcp"
  from_port                    = local.db_port
  to_port                      = local.db_port
  referenced_security_group_id = aws_security_group.db.id
}

resource "aws_vpc_security_group_egress_rule" "api_to_s3" {
  security_group_id = aws_security_group.api.id
  description       = "Package installs through the S3 gateway endpoint only"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
}

# ---------- Database (private subnets) ----------
resource "aws_security_group" "db" {
  name        = "wk-db"
  description = "Database: only the API may connect"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "wk-db" }
}

resource "aws_vpc_security_group_ingress_rule" "db_from_api" {
  security_group_id            = aws_security_group.db.id
  description                  = "Postgres from the API only"
  ip_protocol                  = "tcp"
  from_port                    = local.db_port
  to_port                      = local.db_port
  referenced_security_group_id = aws_security_group.api.id
}
# No egress rules on purpose: the database never starts a connection.
