# Production style: servers live in a PRIVATE subnet with no public IPs at all.
# Systems Manager traffic stays inside AWS through VPC endpoints; a NAT gateway
# handles package downloads. Nothing on the internet can even address these servers.
resource "aws_vpc" "ops" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = "lakeview-ops" }
}

resource "aws_internet_gateway" "ops" {
  vpc_id = aws_vpc.ops.id
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.ops.id
  cidr_block = "10.30.0.0/24"
  tags       = { Name = "lakeview-ops-public" } # only the NAT gateway lives here
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.ops.id
  cidr_block = "10.30.10.0/24"
  tags       = { Name = "lakeview-ops-private" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.ops.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.ops.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_eip" "nat" {
  domain = "vpc"
}

resource "aws_nat_gateway" "ops" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id
  depends_on    = [aws_internet_gateway.ops]
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.ops.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.ops.id
  }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

resource "aws_security_group" "servers" {
  name        = "lakeview-servers"
  description = "No inbound. Outbound only."
  vpc_id      = aws_vpc.ops.id
}

resource "aws_vpc_security_group_egress_rule" "servers_out" {
  security_group_id = aws_security_group.servers.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Endpoints, package repos"
}

# ---------- VPC endpoints: Systems Manager without the internet ----------
resource "aws_security_group" "endpoints" {
  name        = "lakeview-ssm-endpoints"
  description = "HTTPS from the servers to the interface endpoints"
  vpc_id      = aws_vpc.ops.id
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.servers.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
}

resource "aws_vpc_endpoint" "interface" {
  for_each            = toset(["ssm", "ssmmessages", "ec2messages", "logs"])
  vpc_id              = aws_vpc.ops.id
  service_name        = "com.amazonaws.${var.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private.id]
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true
  tags                = { Name = "lakeview-${each.value}" }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.ops.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  tags              = { Name = "lakeview-s3" }
}
