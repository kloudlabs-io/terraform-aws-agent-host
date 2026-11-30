output "instance_id" {
  description = "ID of the host, for `aws ssm start-session --target <ID>`."
  value       = module.host.instance_id
}
