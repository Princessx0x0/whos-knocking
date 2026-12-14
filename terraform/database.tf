# ---------- Postgres on RDS, in the private subnets ----------

# Tells RDS which subnets it may live in (private only, two zones).
resource "aws_db_subnet_group" "main" {
  name       = "wk-db-subnets"
  subnet_ids = aws_subnet.private[*].id
  tags       = { Name = "wk-db-subnets" }
}

resource "aws_db_instance" "main" {
  identifier     = "wk-db"
  engine         = "postgres"
  engine_version = "17"
  instance_class = "db.t4g.micro" # smallest size

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true # encrypted at rest

  db_name  = "guestbook"
  username = "wkadmin" # admin account: only YOU use this, never the app

  # AWS generates the admin password and keeps it in Secrets Manager.
  # It never appears in your code or in Terraform state.
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false # no public IP, ever
  multi_az               = false # one copy is fine for a lab

  backup_retention_period = 1 # keep 1 day of automatic backups
  apply_immediately       = true

  # Lab settings so `terraform destroy` works cleanly. In production: keep a final snapshot
  # and turn deletion protection on.
  skip_final_snapshot = true
  deletion_protection = false

  tags = { Name = "wk-db" }
}
