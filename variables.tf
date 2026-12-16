variable "aws_region" {
  description = "Region de AWS donde se despliega todo"
  type        = string
  default     = "eu-west-1"
}

variable "project_name" {
  description = "Prefijo para nombrar y etiquetar los recursos"
  type        = string
  default     = "aws-3tier"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "azs" {
  type    = list(string)
  default = ["eu-west-1a", "eu-west-1b"]
}

variable "enable_paid_resources" {
  description = "Crear recursos de pago (NAT, ALB, ASG, RDS). Dejar en false para no generar coste."
  type        = bool
  default     = false
}

variable "aws_profile" {
  description = "AWS CLI profile to deploy with"
  type        = string
  default     = "antigua"
}
