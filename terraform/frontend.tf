# ---------- Frontend (public subnet): the shop door, and the honeypot ----------
resource "aws_instance" "frontend" {
  ami                         = data.aws_ami.al2023_arm.id
  instance_type               = "t4g.micro"
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.frontend.id]
  associate_public_ip_address = true                                   # the ONLY public IP in the whole build
  iam_instance_profile        = aws_iam_instance_profile.frontend.name # upload nginx logs only

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  root_block_device {
    encrypted = true
  }

  # Runs once on first boot: installs nginx, the web page, and the proxy to the API.
  # No secrets in here: user data is readable by anyone with EC2 read access.
  user_data = templatefile("${path.module}/frontend-init.sh.tftpl", {
    api_ip = aws_instance.api.private_ip
  })
  user_data_replace_on_change = true

  tags = { Name = "wk-frontend" }

  lifecycle {
    ignore_changes = [ami]
  }
}
