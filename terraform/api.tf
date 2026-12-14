# ---------- API server (private subnet, no public IP) ----------

# Latest Amazon Linux 2023 image for ARM (Graviton) instances.
data "aws_ami" "al2023_arm" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-arm64"]
  }

  filter {
    name   = "architecture"
    values = ["arm64"]
  }
}

resource "aws_instance" "api" {
  ami                         = data.aws_ami.al2023_arm.id
  instance_type               = "t4g.micro"
  subnet_id                   = aws_subnet.private[0].id
  vpc_security_group_ids      = [aws_security_group.api.id]
  associate_public_ip_address = false # private: no way in from the internet

  # IMDSv2 only: blocks a classic trick for stealing a server's AWS credentials (SSRF).
  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = { Name = "wk-api" }
  
  lifecycle {
    ignore_changes = [ami]
  }
}
