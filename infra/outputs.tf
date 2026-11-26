output "instance_ids" {
  value = aws_instance.reporting[*].id
}

output "start_session" {
  description = "Connect to the first server with no SSH key and no open port."
  value       = "aws ssm start-session --target ${aws_instance.reporting[0].id}"
}

output "windows_instance_id" {
  value = aws_instance.windows_web.id
}

output "view_iis_locally" {
  description = "Tunnel the private Windows server's port 80 to your Mac through Session Manager, then open http://localhost:8081"
  value       = "aws ssm start-session --target ${aws_instance.windows_web.id} --document-name AWS-StartPortForwardingSession --parameters portNumber=80,localPortNumber=8081"
}
