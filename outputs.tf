output "instance_id" {
  description = "ID of the EC2 instance; use it to start an SSM session."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Public IPv4 address, used for outbound traffic only; nothing is allowed in."
  value       = aws_instance.this.public_ip
}

output "private_ip" {
  description = "Private IPv4 address."
  value       = aws_instance.this.private_ip
}

output "role_name" {
  description = "Name of the host's IAM role, for attaching more policies outside the module."
  value       = aws_iam_role.this.name
}

output "role_arn" {
  description = "ARN of the host's IAM role."
  value       = aws_iam_role.this.arn
}

output "security_group_id" {
  description = "ID of the host's security group, which has no inbound rules."
  value       = aws_security_group.this.id
}

output "vpc_id" {
  description = "ID of the host's VPC."
  value       = aws_vpc.this.id
}

output "subnet_id" {
  description = "ID of the host's public subnet."
  value       = aws_subnet.public.id
}

output "availability_zone" {
  description = "Availability Zone of the host."
  value       = aws_subnet.public.availability_zone
}

output "memory_alarm_arn" {
  description = "ARN of the memory alarm. Null unless `enable_memory_alarm` is true."
  value       = one(aws_cloudwatch_metric_alarm.memory[*].arn)
}

output "user_data" {
  description = "The rendered cloud-init configuration. Changes only apply to new hosts."
  value       = local.user_data
}
