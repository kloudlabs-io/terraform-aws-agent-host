variable "name" {
  description = "Host name. Also names the VPC, security group, IAM role and instance profile, and prefixes the other resources' names."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,30}[a-z0-9]$", var.name))
    error_message = "Use 2 to 32 lowercase letters, digits and hyphens, starting with a letter and ending with a letter or digit, so it's a valid hostname."
  }
}

variable "display_name" {
  description = "Name used in descriptions, such as the security group's and the memory alarm's. Defaults to `name` in title case."
  type        = string
  default     = null
}

variable "instance_type" {
  description = "EC2 instance type. Match its architecture to the AMI (the default AMI is arm64, for Graviton types)."
  type        = string
}

variable "ami_ssm_parameter" {
  description = "SSM parameter that holds the AMI ID. The AMI is read at creation only: later AMI releases never replace the host."
  type        = string
  default     = "/aws/service/canonical/ubuntu/server/26.04/stable/current/arm64/hvm/ebs-gp3/ami-id"
}

variable "root_volume_size" {
  description = "Size of the encrypted gp3 root volume, in GiB."
  type        = number
  default     = 50

  validation {
    condition     = var.root_volume_size >= 8 && var.root_volume_size <= 16384
    error_message = "The root volume must be between 8 and 16384 GiB."
  }
}

variable "vpc_cidr" {
  description = "CIDR block of the host's own VPC. The public subnet takes its lower half."
  type        = string
  default     = "10.0.0.0/24"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) >= 16 && tonumber(split("/", var.vpc_cidr)[1]) <= 27
    error_message = "Use an IPv4 CIDR block from /16 to /27, so the subnet (one prefix length longer) is at least /28."
  }
}

variable "availability_zone" {
  description = "Availability Zone of the subnet and host. Defaults to the Region's first available zone, which can differ between accounts: set it explicitly for existing hosts."
  type        = string
  default     = null
}

variable "timezone" {
  description = "Host timezone (tz database name). The reboot window is in this timezone."
  type        = string
  default     = "Etc/UTC"
}

variable "swap_size" {
  description = "Size of the swap file, in cloud-init's format (for example `8G`). Null for no swap."
  type        = string
  default     = "8G"
}

variable "reboot_window" {
  description = "systemd OnCalendar expression, without a timezone, for the weekly window in which the host reboots if an update needs it. Null for no automatic reboots."
  type        = string
  default     = "Sun *-*-* 04:00:00"
}

variable "additional_iam_policy_arns" {
  description = "Extra IAM policies for the host's role, on top of `AmazonSSMManagedInstanceCore` and, with `enable_cloudwatch_agent`, `CloudWatchAgentServerPolicy`."
  type        = list(string)
  default     = []
}

variable "enable_cloudwatch_agent" {
  description = "Attach `CloudWatchAgentServerPolicy` to the host's role, so a CloudWatch agent on the host can publish metrics. False leaves the role with SSM only; then there's no memory metric, so `enable_memory_alarm` must be false too, and Compute Optimizer has no memory data."
  type        = bool
  default     = true
}

variable "install_cloudwatch_agent" {
  description = "Install the CloudWatch agent from cloud-init at first boot (Ubuntu, arm64 or amd64), with its package signature checked, publishing memory, swap and root disk use. Needs `enable_cloudwatch_agent`. False leaves installing it to you."
  type        = bool
  default     = false
}

variable "backup_tags" {
  description = "Tags on the root volume that opt it in to snapshots, such as the daily snapshots of terraform-aws-account-baseline. Empty for none."
  type        = map(string)
  default     = { Backup = "daily" }
}

variable "patch_scan_tags" {
  description = "Tags on the instance that opt it in to a patch compliance scan, such as the one in terraform-aws-account-baseline. Empty for none."
  type        = map(string)
  default     = { PatchScan = "daily" }
}

variable "termination_protection" {
  description = "Protect the instance against termination through the API."
  type        = bool
  default     = true
}

variable "detailed_monitoring" {
  description = "Turn on EC2 detailed (1-minute) monitoring, which is charged."
  type        = bool
  default     = false
}

variable "imds_hop_limit" {
  description = "IMDSv2 response hop limit. 2 lets containers on the host reach IMDS; 1 doesn't."
  type        = number
  default     = 2

  validation {
    condition     = var.imds_hop_limit >= 1 && var.imds_hop_limit <= 64
    error_message = "The hop limit must be between 1 and 64."
  }
}

variable "enable_memory_alarm" {
  description = "Create a CloudWatch alarm on the CloudWatch agent's `mem_used_percent` metric. The agent must run on the host."
  type        = bool
  default     = true
}

variable "memory_alarm_threshold" {
  description = "Memory use, in percent, that the alarm fires above for 15 minutes."
  type        = number
  default     = 90
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarm and OK notifications, such as the `alerts_topic_arn` output of terraform-aws-account-baseline. Null for none."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for every resource the module creates, on top of the provider's default tags."
  type        = map(string)
  default     = {}
}
