# Small VPC with one public subnet and NO inbound rules at all. Instances reach Systems Manager
# over HTTPS outbound; nothing can connect in. (Production: private subnets plus VPC endpoints.)
resource "aws_vpc" "ops" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = "lakeview-ops" }
}

resource "aws_internet_gateway" "ops" {
  vpc_id = aws_vpc.ops.id
}

resource "aws_subnet" "ops" {
  vpc_id                  = aws_vpc.ops.id
  cidr_block              = "10.30.1.0/24"
  map_public_ip_on_launch = true
  tags                    = { Name = "lakeview-ops-public" }
}

resource "aws_route_table" "ops" {
  vpc_id = aws_vpc.ops.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.ops.id
  }
}

resource "aws_route_table_association" "ops" {
  subnet_id      = aws_subnet.ops.id
  route_table_id = aws_route_table.ops.id
}

resource "aws_security_group" "servers" {
  name        = "lakeview-reporting-servers"
  description = "No inbound. Outbound only, for Systems Manager and package repos."
  vpc_id      = aws_vpc.ops.id
}

resource "aws_vpc_security_group_egress_rule" "servers_https" {
  security_group_id = aws_security_group.servers.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Systems Manager, S3, package repositories"
}

resource "aws_vpc_security_group_egress_rule" "servers_http" {
  security_group_id = aws_security_group.servers.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "Some package mirrors"
}
