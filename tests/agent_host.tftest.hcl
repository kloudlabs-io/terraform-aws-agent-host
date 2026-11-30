# Plan-only tests against a mocked AWS provider: no credentials, no API calls.
# Run with `terraform init && terraform test`.

mock_provider "aws" {
  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "ami-0123456789abcdef0"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  # The mock would otherwise return a random string, which the role's
  # assume_role_policy rejects as invalid JSON
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name          = "voyager"
  instance_type = "r8g.xlarge"
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_vpc.this.cidr_block == "10.0.0.0/24" && aws_subnet.public.cidr_block == "10.0.0.0/25"
    error_message = "The subnet should be the lower half of the VPC."
  }

  assert {
    condition     = aws_subnet.public.availability_zone == "eu-central-1a" && aws_subnet.public.map_public_ip_on_launch
    error_message = "The subnet should default to the first available zone and give public IPs."
  }

  assert {
    condition     = length(aws_security_group.this.ingress) == 0
    error_message = "The host's security group must have no inbound rules."
  }

  assert {
    condition     = aws_security_group.this.name == "voyager" && aws_security_group.this.description == "Voyager host; no inbound access"
    error_message = "The security group should be named after the host, with a title-case description."
  }

  assert {
    condition = toset(keys(aws_iam_role_policy_attachment.this)) == toset([
      "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
      "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy",
    ])
    error_message = "The role should get only the SSM and CloudWatch agent policies by default."
  }

  assert {
    condition = (
      aws_instance.this.metadata_options[0].http_tokens == "required" &&
      aws_instance.this.metadata_options[0].http_put_response_hop_limit == 2
    )
    error_message = "IMDSv2 should be required, with a hop limit of 2."
  }

  assert {
    condition = (
      aws_instance.this.root_block_device[0].encrypted &&
      aws_instance.this.root_block_device[0].volume_type == "gp3" &&
      aws_instance.this.root_block_device[0].volume_size == 50
    )
    error_message = "The root volume should be an encrypted 50 GiB gp3 volume."
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].tags == tomap({ Name = "voyager-root", Backup = "daily" })
    error_message = "The root volume should carry its name and the Backup = daily tag."
  }

  assert {
    condition     = aws_instance.this.tags == tomap({ Name = "voyager", PatchScan = "daily" })
    error_message = "The instance should carry its name and the PatchScan = daily tag."
  }

  assert {
    condition     = aws_instance.this.disable_api_termination && !aws_instance.this.monitoring
    error_message = "Termination protection should be on and detailed monitoring off."
  }

  assert {
    condition     = aws_instance.this.ami == "ami-0123456789abcdef0"
    error_message = "The AMI should come from the SSM parameter."
  }

  assert {
    condition = (
      strcontains(output.user_data, "hostname: voyager") &&
      strcontains(output.user_data, "timezone: Etc/UTC") &&
      strcontains(output.user_data, "size: 8G") &&
      strcontains(output.user_data, "OnCalendar=Sun *-*-* 04:00:00 Etc/UTC")
    )
    error_message = "cloud-init should set the hostname, timezone, swap and reboot window."
  }

  assert {
    condition     = can(yamldecode(output.user_data))
    error_message = "The rendered cloud-init should be valid YAML."
  }

  assert {
    condition     = !strcontains(output.user_data, "cloudwatch")
    error_message = "cloud-init shouldn't install the CloudWatch agent by default."
  }

  assert {
    condition = (
      aws_cloudwatch_metric_alarm.memory[0].alarm_name == "voyager-memory-high" &&
      aws_cloudwatch_metric_alarm.memory[0].alarm_description == "Voyager memory above 90% for 15 minutes" &&
      aws_cloudwatch_metric_alarm.memory[0].threshold == 90 &&
      length(aws_cloudwatch_metric_alarm.memory[0].alarm_actions) == 0
    )
    error_message = "The memory alarm should exist, at 90%, with no actions without a topic."
  }
}

run "overrides" {
  command = plan

  variables {
    display_name               = "TARS"
    vpc_cidr                   = "10.81.0.0/24"
    availability_zone          = "eu-central-1b"
    timezone                   = "Europe/Berlin"
    root_volume_size           = 200
    additional_iam_policy_arns = ["arn:aws:iam::111111111111:policy/extra"]
    backup_tags                = {}
    patch_scan_tags            = {}
    termination_protection     = false
    alarm_topic_arn            = "arn:aws:sns:eu-central-1:111111111111:alerts"
    memory_alarm_threshold     = 80
    tags                       = { Owner = "agents" }
  }

  assert {
    condition     = aws_subnet.public.cidr_block == "10.81.0.0/25" && aws_subnet.public.availability_zone == "eu-central-1b"
    error_message = "vpc_cidr and availability_zone should place the subnet."
  }

  assert {
    condition     = aws_security_group.this.description == "TARS host; no inbound access"
    error_message = "display_name should be used in descriptions."
  }

  assert {
    condition     = contains(keys(aws_iam_role_policy_attachment.this), "arn:aws:iam::111111111111:policy/extra") && length(aws_iam_role_policy_attachment.this) == 3
    error_message = "Extra policies should be attached on top of the two defaults."
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].tags == tomap({ Name = "voyager-root", Owner = "agents" })
    error_message = "Empty backup_tags should leave the volume out of snapshots."
  }

  assert {
    condition     = aws_instance.this.tags == tomap({ Name = "voyager", Owner = "agents" })
    error_message = "Empty patch_scan_tags should leave the instance out of the patch scan."
  }

  assert {
    condition     = !aws_instance.this.disable_api_termination
    error_message = "termination_protection = false should allow termination."
  }

  assert {
    condition     = strcontains(output.user_data, "OnCalendar=Sun *-*-* 04:00:00 Europe/Berlin")
    error_message = "The reboot window should be in the host's timezone."
  }

  assert {
    condition = (
      aws_cloudwatch_metric_alarm.memory[0].alarm_actions == toset(["arn:aws:sns:eu-central-1:111111111111:alerts"]) &&
      aws_cloudwatch_metric_alarm.memory[0].ok_actions == toset(["arn:aws:sns:eu-central-1:111111111111:alerts"]) &&
      aws_cloudwatch_metric_alarm.memory[0].alarm_description == "TARS memory above 80% for 15 minutes"
    )
    error_message = "The alarm should notify the topic, at the given threshold."
  }
}

run "no_swap_no_reboots_no_alarm" {
  command = plan

  variables {
    swap_size           = null
    reboot_window       = null
    enable_memory_alarm = false
  }

  assert {
    condition     = !strcontains(output.user_data, "swap:") && !strcontains(output.user_data, "reboot-if-required")
    error_message = "Null swap_size and reboot_window should leave them out of cloud-init."
  }

  assert {
    condition     = can(yamldecode(output.user_data))
    error_message = "The rendered cloud-init should still be valid YAML."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.memory) == 0 && output.memory_alarm_arn == null
    error_message = "enable_memory_alarm = false should skip the alarm."
  }
}

run "cloudwatch_agent_installed" {
  command = plan

  variables {
    install_cloudwatch_agent = true
  }

  assert {
    condition     = can(yamldecode(output.user_data))
    error_message = "The rendered cloud-init should be valid YAML."
  }

  assert {
    condition = (
      contains(yamldecode(output.user_data).runcmd, "/usr/local/sbin/install-cloudwatch-agent") &&
      contains(yamldecode(output.user_data).runcmd, "systemctl enable --now reboot-if-required.timer")
    )
    error_message = "cloud-init should run the agent installer as well as enable the reboot timer."
  }

  assert {
    condition = alltrue([
      for f in yamldecode(output.user_data).write_files : strcontains(f.content, "VALIDSIG") && strcontains(f.content, "937616F3450B7D806CBD9725D58167303B789C72")
      if f.path == "/usr/local/sbin/install-cloudwatch-agent"
    ])
    error_message = "The installer should check the package signature against AWS's pinned key."
  }

  assert {
    condition = (
      jsondecode(one([for f in yamldecode(output.user_data).write_files : f.content if f.path == "/usr/local/etc/cloudwatch-agent.json"])).metrics.append_dimensions.InstanceId == "$${aws:InstanceId}" &&
      jsondecode(one([for f in yamldecode(output.user_data).write_files : f.content if f.path == "/usr/local/etc/cloudwatch-agent.json"])).metrics.metrics_collected.mem.measurement == ["mem_used_percent"]
    )
    error_message = "The agent config should publish mem_used_percent with the InstanceId dimension the alarm uses."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.this) == 2 && length(aws_cloudwatch_metric_alarm.memory) == 1
    error_message = "Installing the agent should keep the policy and the alarm."
  }
}

run "cloudwatch_agent_installed_without_reboots" {
  command = plan

  variables {
    install_cloudwatch_agent = true
    reboot_window            = null
  }

  assert {
    condition = (
      yamldecode(output.user_data).runcmd == ["/usr/local/sbin/install-cloudwatch-agent"] &&
      [for f in yamldecode(output.user_data).write_files : f.path] == ["/usr/local/etc/cloudwatch-agent.json", "/usr/local/sbin/install-cloudwatch-agent"]
    )
    error_message = "Without a reboot window, cloud-init should only write and run the agent installer."
  }
}

run "cloudwatch_agent_off" {
  command = plan

  variables {
    enable_cloudwatch_agent    = false
    enable_memory_alarm        = false
    additional_iam_policy_arns = ["arn:aws:iam::111111111111:policy/extra"]
  }

  assert {
    condition = toset(keys(aws_iam_role_policy_attachment.this)) == toset([
      "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
      "arn:aws:iam::111111111111:policy/extra",
    ])
    error_message = "enable_cloudwatch_agent = false should leave SSM and the extra policies only."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.memory) == 0
    error_message = "There should be no memory alarm."
  }
}

run "rejects_memory_alarm_without_agent" {
  command = plan

  variables {
    enable_cloudwatch_agent = false
  }

  expect_failures = [aws_instance.this]
}

run "rejects_install_without_agent" {
  command = plan

  variables {
    enable_cloudwatch_agent  = false
    install_cloudwatch_agent = true
    enable_memory_alarm      = false
  }

  expect_failures = [aws_instance.this]
}

run "rejects_invalid_name" {
  command = plan

  variables {
    name = "Voyager_1"
  }

  expect_failures = [var.name]
}

run "rejects_invalid_vpc_cidr" {
  command = plan

  variables {
    vpc_cidr = "10.0.0.0/30"
  }

  expect_failures = [var.vpc_cidr]
}
