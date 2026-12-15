terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {
    bucket         = "aws-3tier-tf-state-081282691990"
    key            = "aws-3tier/terraform.tfstate"
    region         = "eu-west-1"
    encrypt        = true
    use_lockfile     = true
  }
}

provider "aws" {
  region = var.aws_region
}

