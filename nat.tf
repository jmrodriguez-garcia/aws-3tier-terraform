# One NAT Gateway per AZ (no single point of failure).
# Paid resources: only created when enable_paid_resources = true.

resource "aws_eip" "nat" {
  count  = var.enable_paid_resources ? length(var.azs) : 0
  domain = "vpc"

  tags = {
    Name = "${var.project_name}-nat-eip-${count.index + 1}"
  }
}

resource "aws_nat_gateway" "main" {
  count         = var.enable_paid_resources ? length(var.azs) : 0
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = {
    Name = "${var.project_name}-nat-${count.index + 1}"
  }

  depends_on = [aws_internet_gateway.main]
}

# Each private route table sends internet traffic to the NAT Gateway in its own AZ
resource "aws_route" "private_nat" {
  count                  = var.enable_paid_resources ? length(var.azs) : 0
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[count.index].id
}
