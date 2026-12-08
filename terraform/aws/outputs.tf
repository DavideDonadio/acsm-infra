output "instance_id" {
  description = "EC2 instance ID for AC-SERVER."
  value       = aws_instance.ac_server.id
}

output "instance_public_ip" {
  description = "Current public IPv4 address of AC-SERVER (empty when stopped)."
  value       = aws_instance.ac_server.public_ip
}

output "instance_state" {
  description = "Current EC2 instance state."
  value       = aws_instance.ac_server.instance_state
}

output "security_group_id" {
  description = "ID of the ACSM security group."
  value       = aws_security_group.acsm.id
}
