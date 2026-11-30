# An always-on EC2 host for coding agents. No inbound access: reach it over
# an overlay network such as Tailscale, or SSM Session Manager.
#
# Account-level pieces (Compute Optimizer, the alerts topic, daily snapshots,
# the patch scan) live in terraform-aws-account-baseline; this module only
# tags its volume and instance so those policies pick them up.

locals {
  display_name      = coalesce(var.display_name, title(var.name))
  availability_zone = coalesce(var.availability_zone, try(data.aws_availability_zones.available[0].names[0], null))

  user_data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
    hostname      = var.name
    timezone      = var.timezone
    swap_size     = var.swap_size
    reboot_window = var.reboot_window
  })
}

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# SSM and the CloudWatch agent, plus any extra policies; no admin
# credentials on the host
resource "aws_iam_role" "this" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = toset(concat(
    [
      "arn:${data.aws_partition.this.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore",
      "arn:${data.aws_partition.this.partition}:iam::aws:policy/CloudWatchAgentServerPolicy",
    ],
    var.additional_iam_policy_arns,
  ))

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_instance_profile" "this" {
  name = var.name
  role = aws_iam_role.this.name
  tags = var.tags
}

data "aws_partition" "this" {}

resource "aws_instance" "this" {
  ami                    = data.aws_ssm_parameter.ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = aws_iam_instance_profile.this.name

  monitoring              = var.detailed_monitoring
  disable_api_termination = var.termination_protection

  # Hostname, timezone, swap and the weekly reboot window only; install
  # tools and configure the host separately
  user_data = local.user_data

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = var.imds_hop_limit
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true

    tags = merge(var.tags, { Name = "${var.name}-root" }, var.backup_tags)
  }

  tags = merge(var.tags, { Name = var.name }, var.patch_scan_tags)

  lifecycle {
    # A newer AMI or a cloud-init change must never replace the host
    ignore_changes = [ami, user_data]
  }
}
