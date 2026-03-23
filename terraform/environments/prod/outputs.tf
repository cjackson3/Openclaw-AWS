output "instance_name" {
  description = "Lightsail instance name"
  value       = module.openclaw.instance_name
}

output "static_ip" {
  description = "Static public IP of the Lightsail instance"
  value       = module.openclaw.static_ip
}

output "ssm_activation_id" {
  description = "SSM activation ID — use to register the instance with SSM"
  value       = module.openclaw.ssm_activation_id
}

output "ssm_activation_code" {
  description = "SSM activation code (sensitive, one-time use)"
  value       = module.openclaw.ssm_activation_code
  sensitive   = true
}

output "ssm_connect_command" {
  description = "Command to connect via SSM once the instance is registered"
  value       = "aws ssm start-session --target <MANAGED_INSTANCE_ID> --region eu-central-1"
}
