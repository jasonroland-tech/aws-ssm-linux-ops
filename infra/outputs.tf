output "instance_ids" {
  value = aws_instance.reporting[*].id
}

output "start_session" {
  description = "Connect to the first server with no SSH key and no open port."
  value       = "aws ssm start-session --target ${aws_instance.reporting[0].id}"
}
