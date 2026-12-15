output "vpc_id" {
  description = "Lab VPC id."
  value       = aws_vpc.lab.id
}

output "security_group_id" {
  description = "Lab security group id."
  value       = aws_security_group.lab.id
}

output "ai_app_instance_id" {
  description = "Instance id of the AI application host (t3a.medium)."
  value       = aws_instance.app.id
}

output "fortiaigate_instance_id" {
  description = "Instance id of the FortiAIGate GPU host (g6e.2xlarge)."
  value       = aws_instance.gpu.id
}

output "ai_app_public_ip" {
  description = "Public IP of the AI application host."
  value       = aws_instance.app.public_ip
}

output "fortiaigate_public_ip" {
  description = "Public IP of the FortiAIGate GPU host."
  value       = aws_instance.gpu.public_ip
}

output "ssh_ai_app" {
  description = "SSH command for the AI application host."
  value       = "ssh -i ${local.key_name}.pem ubuntu@${aws_instance.app.public_ip}"
}

output "ssh_fortiaigate" {
  description = "SSH command for the FortiAIGate GPU host."
  value       = "ssh -i ${local.key_name}.pem ubuntu@${aws_instance.gpu.public_ip}"
}

output "fortiaigate_webui" {
  description = "FortiAIGate WebUI (FortiAIGate First-Time Configuration, FORTIAIGATE-FIRST-CONFIG.md)."
  value       = "https://${aws_instance.gpu.public_ip}/ui"
}

output "openwebui" {
  description = "Open WebUI on the AI application host."
  value       = "http://${aws_instance.app.public_ip}:3000/"
}

output "mcp_servers" {
  description = "mcp-finance-demo MCP endpoints (safe / malicious)."
  value = {
    safe      = "http://${aws_instance.app.public_ip}:8000/mcp"
    malicious = "http://${aws_instance.app.public_ip}:8001/mcp"
  }
}

output "private_key_file" {
  description = "Where the generated SSH private key was written (empty when an existing key pair is used)."
  value       = local.use_existing_key ? "(existing key pair: ${local.key_name})" : "${path.module}/${var.key_name}.pem"
}

output "stop_to_save_cost" {
  description = "Day-before PREPARATION step: stop both instances to save GPU cost."
  value       = "aws ec2 stop-instances --region ${var.aws_region} --instance-ids ${aws_instance.gpu.id} ${aws_instance.app.id}"
}
