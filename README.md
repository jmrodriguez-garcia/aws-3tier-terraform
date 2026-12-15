# AWS 3-Tier Architecture with Terraform

![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-eu--west--1-FF9900?logo=amazonaws&logoColor=white)
![Status](https://img.shields.io/badge/status-work%20in%20progress-yellow)

Infrastructure as Code for a classic, highly available **3-tier web architecture** on AWS, written by hand in Terraform while preparing for the **AWS Certified Solutions Architect – Associate** exam.

- **Presentation tier:** Application Load Balancer in public subnets
- **Application tier:** EC2 instances in an Auto Scaling Group in private subnets
- **Data tier:** Amazon RDS (MySQL) Multi-AZ in private subnets
- **State:** remote Terraform state in S3 with versioning and native locking

## Architecture

```mermaid
flowchart TB
    internet((Internet))

    subgraph vpc["VPC 10.0.0.0/16 · eu-west-1"]
        igw[Internet Gateway]

        subgraph az1["AZ eu-west-1a"]
            pub1["Public subnet<br/>10.0.0.0/24"]
            priv1["Private subnet<br/>10.0.2.0/24"]
        end

        subgraph az2["AZ eu-west-1b"]
            pub2["Public subnet<br/>10.0.1.0/24"]
            priv2["Private subnet<br/>10.0.3.0/24"]
        end

        alb["Application Load Balancer<br/>SG: alb"]
        asg["Auto Scaling Group · EC2<br/>SG: app"]
        rds[("RDS MySQL Multi-AZ<br/>SG: db")]
        nat[NAT Gateway]
    end

    internet --> igw --> alb
    alb -- "HTTP 80" --> asg
    asg -- "MySQL 3306" --> rds
    asg -. "outbound only" .-> nat --> igw
    pub1 & pub2 --- alb
    priv1 & priv2 --- asg
    priv1 & priv2 --- rds
```

### Security groups (chained by reference)

| Security group | Inbound rule | Source |
|---|---|---|
| `alb` | HTTP 80 | `0.0.0.0/0` (Internet) |
| `app` | HTTP 80 | security group `alb` |
| `db`  | MySQL 3306 | security group `app` |

Each tier only trusts the tier in front of it. Rules reference **security groups instead of IP ranges**, so they keep working when instances or load balancer nodes change IPs.

## Design decisions

- **Two Availability Zones** for every tier: if one AZ fails, the other keeps serving traffic.
- **Public vs private subnets:** only the load balancer (and the NAT Gateway) live in public subnets. A subnet is public because its route table has `0.0.0.0/0 → Internet Gateway`; the private route table has no Internet route.
- **No hard-coded values:** subnets are created with `count = length(var.azs)` and `cidrsubnet()`, so adding a third AZ is a one-line change in `variables.tf`.
- **Remote state:** stored in an S3 bucket with versioning, public access blocked, encryption and S3 native locking (`use_lockfile`), created separately in [`bootstrap/`](bootstrap/) to solve the chicken-and-egg problem.
- **Cost awareness:** everything deployed so far is free. Hourly-billed resources (NAT Gateway, ALB, EC2, RDS) are deployed only for testing and destroyed afterwards.

## Project structure

```
.
├── bootstrap/        # S3 bucket for the remote state (applied once)
│   └── main.tf
├── providers.tf      # Terraform/AWS provider versions and S3 backend
├── variables.tf      # Region, project name, VPC CIDR, AZs
├── main.tf           # VPC, subnets, IGW, route tables, DB subnet group
├── security.tf       # Security groups alb → app → db
└── outputs.tf        # VPC, subnet, SG and DB subnet group IDs
```

## Progress

- [x] VPC, 2 public + 2 private subnets across 2 AZs
- [x] Internet Gateway, public and private route tables
- [x] Security groups chained ALB → app → DB
- [x] DB subnet group for RDS
- [x] Remote state in S3 with versioning and locking
- [ ] IAM role + instance profile for EC2
- [ ] Launch template + Auto Scaling Group
- [ ] Application Load Balancer + target group
- [ ] NAT Gateway for private subnet egress
- [ ] RDS MySQL Multi-AZ
- [ ] CI: `terraform fmt` / `validate` on GitHub Actions

## Usage

Prerequisites: Terraform ≥ 1.17, AWS CLI configured with credentials.

```bash
# 1. Create the state bucket (once)
cd bootstrap
terraform init
terraform apply
cd ..

# 2. Deploy the infrastructure
terraform init
terraform plan
terraform apply

# 3. Tear down when finished
terraform destroy
```

> The S3 bucket name must be globally unique: change it in `bootstrap/main.tf` and in the `backend "s3"` block of `providers.tf`.

## Estimated cost (eu-west-1)

| Component | Cost |
|---|---|
| VPC, subnets, IGW, route tables, security groups, DB subnet group | Free |
| S3 remote state (a few KB) | < $0.01 / month |
| NAT Gateway + ALB + 2× t3.micro + RDS db.t3.micro Multi-AZ | ≈ $0.15 / hour while running |

## Author

**Juan Miguel Rodríguez** · [GitHub](https://github.com/jmrodriguez-garcia)
