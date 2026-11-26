# ---------- Configuration management: Ansible baseline enforced by State Manager ----------
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "config" {
  bucket        = "lakeview-ops-config-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "config" {
  bucket                  = aws_s3_bucket.config.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "playbook" {
  bucket = aws_s3_bucket.config.id
  key    = "ansible/site.yml"
  source = "${path.module}/../ansible/site.yml"
  etag   = filemd5("${path.module}/../ansible/site.yml") # re-upload whenever the playbook changes
}

# A Run Command document: install Ansible if needed, fetch the playbook, apply it locally.
resource "aws_ssm_document" "apply_baseline" {
  name            = "Lakeview-ApplyLinuxBaseline"
  document_type   = "Command"
  document_format = "YAML"
  content         = <<-DOC
    schemaVersion: "2.2"
    description: Apply the Lakeview Linux baseline with Ansible (local connection).
    parameters:
      PlaybookS3Uri:
        type: String
        default: s3://${aws_s3_bucket.config.id}/ansible/site.yml
    mainSteps:
      - action: aws:runShellScript
        name: applyBaseline
        inputs:
          timeoutSeconds: "900"
          runCommand:
            - set -euo pipefail
            - export PATH=$PATH:/usr/local/bin
            - command -v ansible-playbook >/dev/null || (dnf install -y -q python3-pip && python3 -m pip install -q ansible-core)
            - aws s3 cp "{{ PlaybookS3Uri }}" /tmp/lakeview-site.yml --only-show-errors
            - ansible-playbook -i localhost, -c local /tmp/lakeview-site.yml
  DOC
}

# State Manager re-applies the baseline every 30 minutes. Anything changed by hand drifts back.
resource "aws_ssm_association" "baseline" {
  name                = aws_ssm_document.apply_baseline.name
  association_name    = "lakeview-linux-baseline"
  schedule_expression = "rate(30 minutes)"
  max_concurrency     = "50%"
  max_errors          = "1"

  targets {
    key    = "tag:Role"
    values = ["reporting"]
  }

  depends_on = [aws_s3_object.playbook]
}

# ---------- Windows desired state: IIS installed, a health page, and baseline settings ----------
resource "aws_ssm_document" "windows_baseline" {
  name            = "Lakeview-ApplyWindowsBaseline"
  document_type   = "Command"
  document_format = "YAML"
  content         = <<-DOC
    schemaVersion: "2.2"
    description: Lakeview Windows web baseline (idempotent PowerShell; safe to run every 30 minutes).
    mainSteps:
      - action: aws:runPowerShellScript
        name: applyBaseline
        inputs:
          timeoutSeconds: "1200"
          runCommand:
            - $ErrorActionPreference = 'Stop'
            - if (-not (Get-WindowsFeature Web-Server).Installed) { Install-WindowsFeature Web-Server -IncludeManagementTools | Out-Null; 'Installed IIS' }
            - Set-Content -Path C:\inetpub\wwwroot\health.html -Value 'ok' -Encoding ascii
            - Set-Content -Path C:\inetpub\wwwroot\index.html -Value '<h1>Lakeview Reporting</h1><p>Served by IIS on Windows Server 2022, managed by Systems Manager.</p>' -Encoding ascii
            - Set-Service -Name W3SVC -StartupType Automatic; Start-Service W3SVC
            - Set-NetFirewallProfile -Profile Domain,Public,Private -Enabled True
            - "Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 1  # RDP off: access is Session Manager"
            - Set-Content -Path C:\ProgramData\lakeview-baseline.txt -Value 'baseline=v1'
            - Get-Service W3SVC | Select-Object Name, Status, StartType | Format-Table | Out-String
  DOC
}

resource "aws_ssm_association" "windows_baseline" {
  name                = aws_ssm_document.windows_baseline.name
  association_name    = "lakeview-windows-baseline"
  schedule_expression = "rate(30 minutes)"
  targets {
    key    = "tag:Role"
    values = ["reporting-web"]
  }
}
