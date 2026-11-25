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
            - command -v ansible-playbook >/dev/null || (dnf install -y -q python3-pip && python3 -m pip install -q ansible-core)
            - export PATH=$PATH:/usr/local/bin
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
