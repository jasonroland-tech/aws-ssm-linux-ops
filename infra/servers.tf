# Latest Amazon Linux 2023, looked up at plan time from AWS's public parameter.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_iam_role" "server" {
  name = "lakeview-reporting-server"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# What lets Systems Manager manage the server: sessions, run command, patching, inventory.
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.server.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "read_baseline" {
  name = "read-ansible-baseline"
  role = aws_iam_role.server.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "s3:GetObject"
      Resource = "${aws_s3_bucket.config.arn}/ansible/*"
    }]
  })
}

resource "aws_iam_instance_profile" "server" {
  name = "lakeview-reporting-server"
  role = aws_iam_role.server.name
}

resource "aws_instance" "reporting" {
  count                       = var.server_count
  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.private.id
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.servers.id]
  iam_instance_profile        = aws_iam_instance_profile.server.name
  # No key_name: there is no SSH key for this fleet. Access is Session Manager only.

  metadata_options {
    http_tokens   = "required" # IMDSv2 only, blocks a common credential theft trick
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = {
    Name       = "lakeview-reporting-${count.index + 1}"
    Role       = "reporting"
    PatchGroup = var.patch_group # Patch Manager uses this exact tag key
  }

  lifecycle {
    ignore_changes = [ami] # new AMIs come through patching, not by replacing servers
  }
}

# ---------- A Windows Server running IIS (the reporting web front end) ----------
data "aws_ssm_parameter" "windows2022" {
  name = "/aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base"
}

resource "aws_instance" "windows_web" {
  ami                         = data.aws_ssm_parameter.windows2022.value
  instance_type               = var.windows_instance_type
  subnet_id                   = aws_subnet.private.id
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.servers.id]
  iam_instance_profile        = aws_iam_instance_profile.server.name
  # No key pair: no RDP password to manage. Access is Session Manager (PowerShell or port forwarding).

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 40
    encrypted   = true
  }

  tags = {
    Name       = "lakeview-web-win-1"
    Role       = "reporting-web"
    PatchGroup = var.windows_patch_group
  }

  lifecycle {
    ignore_changes = [ami]
  }
}
