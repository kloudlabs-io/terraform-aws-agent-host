# One host, with its alarms going to the account's alerts topic. Replace the
# values below with your own.

provider "aws" {
  region = "eu-central-1"
}

# Account-level pieces: the alerts topic, daily snapshots of volumes tagged
# Backup = daily, and the patch scan of instances tagged PatchScan = daily
module "baseline" {
  source = "github.com/kloudlabs-io/terraform-aws-account-baseline?ref=v1.2.0"

  name          = "example-fleet"
  budget_limit  = 300
  budget_emails = ["aws-alerts@example.com"]

  create_alerts_topic    = true
  alerts_emails          = ["aws-alerts@example.com"]
  enable_daily_snapshots = true
  enable_patch_scan      = true
}

module "host" {
  source = "../.."

  name         = "example"
  display_name = "Example"

  instance_type     = "r8g.xlarge"
  ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/26.04/stable/current/arm64/hvm/ebs-gp3/ami-id"
  root_volume_size  = 200

  vpc_cidr          = "10.80.0.0/24"
  availability_zone = "eu-central-1a"

  timezone      = "Europe/Berlin"
  swap_size     = "8G"
  reboot_window = "Sun *-*-* 04:00:00"

  additional_iam_policy_arns = []
  backup_tags                = { Backup = "daily" }
  patch_scan_tags            = { PatchScan = "daily" }
  termination_protection     = true
  detailed_monitoring        = false
  imds_hop_limit             = 2

  enable_cloudwatch_agent  = true
  install_cloudwatch_agent = true

  enable_memory_alarm    = true
  memory_alarm_threshold = 90
  alarm_topic_arn        = module.baseline.alerts_topic_arn

  tags = {}
}
