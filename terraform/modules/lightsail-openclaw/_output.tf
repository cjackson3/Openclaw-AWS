output "instance_name" {
  description = "Name of the Lightsail instance"
  value       = aws_lightsail_instance.main.name
}

output "instance_arn" {
  description = "ARN of the Lightsail instance"
  value       = aws_lightsail_instance.main.arn
}

output "static_ip" {
  description = "Static IP address of the instance"
  value       = aws_lightsail_static_ip.this.ip_address
}

output "ssm_activation_id" {
  description = "SSM hybrid activation ID"
  value       = aws_ssm_activation.lightsail_ssm.id
}

output "ssm_activation_code" {
  description = "SSM hybrid activation code (one-time use)"
  value       = aws_ssm_activation.lightsail_ssm.activation_code
  sensitive   = true
}

output "ssm_role_arn" {
  description = "ARN of the IAM role used for SSM"
  value       = aws_iam_role.ssm_role.arn
}

output "iam_access_key_id" {
  description = "IAM access key ID for the Lightsail instance"
  value       = aws_iam_access_key.lightsail.id
  sensitive   = true
}
