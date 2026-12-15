output "vpc_id" {
  description = "Id de la VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "Ids de las subnets públicas"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Ids de las subnets privadas"
  value       = aws_subnet.private[*].id
}

output "alb_sg_id" {
  description = "Id del Security Group del Application Load Balancer"
  value       = aws_security_group.alb.id
}

output "db_subnet_group_id" {
  description = "Id del DB Subnet Group"
  value       = aws_db_subnet_group.main.id
}

output "alb_dns_name" {
  description = "DNS name del Application Load Balancer"
  value       = var.enable_paid_resources ? aws_lb.app[0].dns_name : "ALB desactivado (enable_paid_resources = false)"
}
