# The host's own network: one public subnet in one Availability Zone, no NAT
# gateway. The public IPv4 address is for outbound traffic only; nothing is
# allowed in.

data "aws_availability_zones" "available" {
  count = var.availability_zone == null ? 1 : 0

  state = "available"
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.tags, { Name = var.name })
}

# Strip the default security group's rules so nothing can use it by accident
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-default" })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = var.name })
}

# The lower half of the VPC; the upper half is left for later use
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 1, 0)
  availability_zone       = local.availability_zone
  map_public_ip_on_launch = true

  tags = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# No inbound rules: access goes through an overlay network such as
# Tailscale, or SSM Session Manager
resource "aws_security_group" "this" {
  name        = var.name
  description = "${local.display_name} host; no inbound access"
  vpc_id      = aws_vpc.this.id

  # Explicitly empty, so an inbound rule added outside Terraform is removed
  # on the next apply
  ingress = []

  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = var.name })
}
