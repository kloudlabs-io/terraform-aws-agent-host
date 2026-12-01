# terraform-aws-agent-host

Terraform module for an always-on EC2 host for coding agents, such as Claude Code, with no inbound network access.
Reach it over an overlay network such as Tailscale, or with SSM Session Manager.

## What it sets up

| Resource       | Setting                                                                                     |
| -------------- | ------------------------------------------------------------------------------------------- |
| VPC            | The host's own, with one public subnet in one Availability Zone and no NAT gateway          |
| Security group | No inbound rules; the VPC's default security group has its rules stripped                   |
| IAM role       | `AmazonSSMManagedInstanceCore` and `CloudWatchAgentServerPolicy` (optional), plus extras    |
| EC2 instance   | IMDSv2 required, no key pair, termination protection, Ubuntu 26.04 arm64 by default         |
| Root volume    | Encrypted gp3, tagged `Backup = daily`                                                      |
| cloud-init     | Hostname, timezone, swap file, a weekly reboot window and, optionally, the CloudWatch agent |
| Memory alarm   | CloudWatch agent `mem_used_percent` above 90% for 15 minutes                                |

The AMI is read from an SSM parameter when the host is created.
Neither a newer AMI nor a cloud-init change ever replaces the host: both are in `ignore_changes`.

The reboot window is a systemd timer that reboots only if `/var/run/reboot-required` exists.
`unattended-upgrades`, which is on by default on Ubuntu, installs the security updates.

## Account-level pieces

A second host in the same account must not create account-wide resources again, so the module creates none.
Use [`terraform-aws-account-baseline`](https://github.com/kloudlabs-io/terraform-aws-account-baseline) for:

- **Daily snapshots:** `enable_daily_snapshots` snapshots volumes tagged `Backup = daily`, which this module's root volume carries by default (`backup_tags`)
- **Patch compliance scan:** `enable_patch_scan` scans instances tagged `PatchScan = daily`, which this module's instance carries by default (`patch_scan_tags`)
- **Alerts topic:** `create_alerts_topic` creates a topic CloudWatch can publish to; pass its `alerts_topic_arn` output as `alarm_topic_arn`
- **Compute Optimizer:** enrolled by default; it uses the CloudWatch agent's memory metric for instance-type recommendations

## Host configuration

The module only does what cloud-init does at first boot.
Users, SSH, an overlay network and tools are installed separately, for example with a setup script run over SSM.

### CloudWatch agent

The memory alarm and Compute Optimizer's memory data need the CloudWatch agent on the host, publishing `mem_used_percent` with the `InstanceId` dimension.

- **Policy:** `enable_cloudwatch_agent` (default true) attaches `CloudWatchAgentServerPolicy` to the host's role
  - Set it to false for a role with SSM only; set `enable_memory_alarm` to false too, since the alarm would never get data, and Compute Optimizer then has no memory data
- **Install:** `install_cloudwatch_agent` (default false) installs the agent from cloud-init at first boot, on Ubuntu arm64 or amd64
  - The package must carry a valid signature from AWS's CloudWatch agent key, pinned by fingerprint
  - It publishes memory, swap and root disk use every 60 seconds, and no logs
  - Otherwise install the agent yourself, with the same metric and dimension
- Like any cloud-init change, turning on `install_cloudwatch_agent` only affects new hosts

## Usage

```hcl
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
  source = "github.com/kloudlabs-io/terraform-aws-agent-host?ref=v1.1.0"

  name              = "example"
  instance_type     = "r8g.xlarge"
  root_volume_size  = 200
  availability_zone = "eu-central-1a"
  timezone          = "Europe/Berlin"
  alarm_topic_arn   = module.baseline.alerts_topic_arn
}
```

Pin `ref` to a release tag.
See [`examples/complete`](examples/complete) for every input.

Give each host in an account its own `name` and `vpc_cidr`.
Set `availability_zone` explicitly for an existing host: the default is the Region's first available zone, which can change.

## Known accepted findings

Trivy reports findings that this module accepts by design; see [`.trivyignore.yaml`](.trivyignore.yaml):

- `AWS-0104`: unrestricted egress; agents reach package registries, APIs and Git hosts
- `AWS-0164`: the subnet gives public IPv4 addresses, for outbound traffic without a NAT gateway
- `AWS-0178`: no VPC flow logs; nothing is allowed in

## Development

Hooks need Terraform, TFLint, terraform-docs, Trivy, gitleaks and Node.js installed locally; the other hooks install themselves.

Tests in `tests/` run against a mocked AWS provider, so they need no credentials.

```shell
pre-commit install
pre-commit run --all-files
terraform init && terraform test
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.5.0 |
| aws | >= 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | >= 6.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_metric_alarm.memory](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_default_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_security_group) | resource |
| [aws_iam_instance_profile.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_instance.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway) | resource |
| [aws_route_table.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table_association.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_subnet.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc) | resource |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |
| [aws_iam_policy_document.ec2_assume](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_ssm_parameter.ami](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| instance\_type | EC2 instance type. Match its architecture to the AMI (the default AMI is arm64, for Graviton types). | `string` | n/a | yes |
| name | Host name. Also names the VPC, security group, IAM role and instance profile, and prefixes the other resources' names. | `string` | n/a | yes |
| additional\_iam\_policy\_arns | Extra IAM policies for the host's role, on top of `AmazonSSMManagedInstanceCore` and, with `enable_cloudwatch_agent`, `CloudWatchAgentServerPolicy`. | `list(string)` | `[]` | no |
| alarm\_topic\_arn | SNS topic for alarm and OK notifications, such as the `alerts_topic_arn` output of terraform-aws-account-baseline. Null for none. | `string` | `null` | no |
| ami\_ssm\_parameter | SSM parameter that holds the AMI ID. The AMI is read at creation only: later AMI releases never replace the host. | `string` | `"/aws/service/canonical/ubuntu/server/26.04/stable/current/arm64/hvm/ebs-gp3/ami-id"` | no |
| availability\_zone | Availability Zone of the subnet and host. Defaults to the Region's first available zone, which can differ between accounts: set it explicitly for existing hosts. | `string` | `null` | no |
| backup\_tags | Tags on the root volume that opt it in to snapshots, such as the daily snapshots of terraform-aws-account-baseline. Empty for none. | `map(string)` | ```{ "Backup": "daily" }``` | no |
| detailed\_monitoring | Turn on EC2 detailed (1-minute) monitoring, which is charged. | `bool` | `false` | no |
| display\_name | Name used in descriptions, such as the security group's and the memory alarm's. Defaults to `name` in title case. | `string` | `null` | no |
| enable\_cloudwatch\_agent | Attach `CloudWatchAgentServerPolicy` to the host's role, so a CloudWatch agent on the host can publish metrics. False leaves the role with SSM only; then there's no memory metric, so `enable_memory_alarm` must be false too, and Compute Optimizer has no memory data. | `bool` | `true` | no |
| enable\_memory\_alarm | Create a CloudWatch alarm on the CloudWatch agent's `mem_used_percent` metric. The agent must run on the host. | `bool` | `true` | no |
| imds\_hop\_limit | IMDSv2 response hop limit. 2 lets containers on the host reach IMDS; 1 doesn't. | `number` | `2` | no |
| install\_cloudwatch\_agent | Install the CloudWatch agent from cloud-init at first boot (Ubuntu, arm64 or amd64), with its package signature checked, publishing memory, swap and root disk use. Needs `enable_cloudwatch_agent`. False leaves installing it to you. | `bool` | `false` | no |
| memory\_alarm\_threshold | Memory use, in percent, that the alarm fires above for 15 minutes. | `number` | `90` | no |
| patch\_scan\_tags | Tags on the instance that opt it in to a patch compliance scan, such as the one in terraform-aws-account-baseline. Empty for none. | `map(string)` | ```{ "PatchScan": "daily" }``` | no |
| reboot\_window | systemd OnCalendar expression, without a timezone, for the weekly window in which the host reboots if an update needs it. Null for no automatic reboots. | `string` | `"Sun *-*-* 04:00:00"` | no |
| root\_volume\_size | Size of the encrypted gp3 root volume, in GiB. | `number` | `50` | no |
| swap\_size | Size of the swap file, in cloud-init's format (for example `8G`). Null for no swap. | `string` | `"8G"` | no |
| tags | Tags for every resource the module creates, on top of the provider's default tags. | `map(string)` | `{}` | no |
| termination\_protection | Protect the instance against termination through the API. | `bool` | `true` | no |
| timezone | Host timezone (tz database name). The reboot window is in this timezone. | `string` | `"Etc/UTC"` | no |
| vpc\_cidr | CIDR block of the host's own VPC. The public subnet takes its lower half. | `string` | `"10.0.0.0/24"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| availability\_zone | Availability Zone of the host. |
| instance\_id | ID of the EC2 instance; use it to start an SSM session. |
| memory\_alarm\_arn | ARN of the memory alarm. Null unless `enable_memory_alarm` is true. |
| private\_ip | Private IPv4 address. |
| public\_ip | Public IPv4 address, used for outbound traffic only; nothing is allowed in. |
| role\_arn | ARN of the host's IAM role. |
| role\_name | Name of the host's IAM role, for attaching more policies outside the module. |
| security\_group\_id | ID of the host's security group, which has no inbound rules. |
| subnet\_id | ID of the host's public subnet. |
| user\_data | The rendered cloud-init configuration. Changes only apply to new hosts. |
| vpc\_id | ID of the host's VPC. |
<!-- END_TF_DOCS -->

## License

[MIT](LICENSE)
