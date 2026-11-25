# Every Session Manager session is logged: who connected, to which server, and every command.
resource "aws_cloudwatch_log_group" "sessions" {
  name              = "/lakeview/ssm-sessions"
  retention_in_days = 30
}

resource "aws_iam_role_policy" "session_logs" {
  name = "write-session-logs"
  role = aws_iam_role.server.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"]
      Resource = "*"
    }]
  })
}

# The account wide Session Manager preferences document.
resource "aws_ssm_document" "session_prefs" {
  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"
  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Lakeview Session Manager settings"
    sessionType   = "Standard_Stream"
    inputs = {
      cloudWatchLogGroupName      = aws_cloudwatch_log_group.sessions.name
      cloudWatchEncryptionEnabled = false
      cloudWatchStreamingEnabled  = true
      idleSessionTimeout          = "20"
      runAsEnabled                = false
      shellProfile = {
        linux = "cd ~ && echo 'Lakeview Health: this session is recorded.'"
      }
    }
  })
}
