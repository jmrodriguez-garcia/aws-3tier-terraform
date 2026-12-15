# AWS 3-Tier Architecture with Terraform

![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-eu--west--1-FF9900?logo=amazonaws&logoColor=white)
![Terraform checks](https://github.com/jmrodriguez-garcia/aws-3tier-terraform/actions/workflows/terraform.yml/badge.svg)

Infrastructure as Code for a classic, highly available **3-tier web architecture** on AWS, written by hand in Terraform while preparing for the **AWS Certified Solutions Architect – Associate** exam.

- **Presentation tier:** Application Load Balancer in public subnets
- **Application tier:** EC2 instances in an Auto Scaling Group in private subnets, with CPU target-tracking scaling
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
        nat[NAT Gateway per AZ]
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

## Status page

Every instance builds a status page at boot (`user_data.sh`) that represents the three tiers and **validates them end to end**:

- **Tier 1 – Presentation:** the request arrived through the Application Load Balancer.
- **Tier 2 – Application:** the instance that answered: AZ, instance ID, private IP, subnet and the fact that it has no public IP (metadata read with IMDSv2).
- **Tier 3 – Data:** a live check against the RDS endpoint: it opens a TCP connection to port 3306 through the security group chain and reads the MySQL greeting, showing the server version and latency. No credentials are needed for this check.

Refreshing the page shows the load balancer alternating between instances in different Availability Zones.

![Status page preview](docs/status-page-preview.png)

<sub>Preview rendered with sample values. A screenshot from a real deployment will replace it after the full deployment test.</sub>

## Design decisions

- **Two Availability Zones** for every tier: if one AZ fails, the other keeps serving traffic.
- **Public vs private subnets:** only the load balancer (and the NAT Gateway) live in public subnets. A subnet is public because its route table has `0.0.0.0/0 → Internet Gateway`; each private route table (one per AZ) only gets `0.0.0.0/0 → NAT Gateway` in its own AZ.
- **No hard-coded values:** subnets are created with `count = length(var.azs)` and `cidrsubnet()`, so adding a third AZ is a one-line change in `variables.tf`.
- **Remote state:** stored in an S3 bucket with versioning, public access blocked, encryption and S3 native locking (`use_lockfile`), created separately in [`bootstrap/`](bootstrap/) to solve the chicken-and-egg problem.
- **Cost switch:** every hourly-billed resource (NAT Gateway, ALB, Auto Scaling Group, RDS) is created with `count = var.enable_paid_resources ? ... : 0`. The variable defaults to `false`, so a plain `terraform apply` only deploys the free foundation; paid resources are enabled explicitly for testing and destroyed afterwards.
- **Self-healing compute:** the Auto Scaling Group uses `health_check_type = "ELB"`, so instances that fail the load balancer health check are replaced automatically, not just taken out of rotation.
- **No secrets in code:** EC2 gets permissions through an IAM role and instance profile (SSM Session Manager, no SSH keys or open port 22), instances enforce IMDSv2, and the RDS master password is generated and stored by AWS Secrets Manager (`manage_master_user_password`).
- **Database:** RDS MySQL Multi-AZ for automatic failover, encrypted at rest, not publicly accessible, reachable only from the `app` security group.
- **NAT Gateway per AZ:** each private subnet routes outbound traffic through the NAT Gateway in its own AZ, so losing one AZ does not cut internet egress for the other (no single point of failure).
- **Auto scaling:** a target-tracking policy keeps the group's average CPU around 50%, scaling between 2 and 4 instances.

## Project structure

```
.
├── bootstrap/        # S3 bucket for the remote state (applied once)
│   └── main.tf
├── .github/workflows/terraform.yml  # CI: fmt + validate on every push
├── providers.tf      # Terraform/AWS provider versions and S3 backend
├── variables.tf      # Region, project name, VPC CIDR, AZs, cost switch
├── main.tf           # VPC, subnets, IGW, route tables, DB subnet group
├── nat.tf            # NAT Gateway per AZ + private routes   (paid)
├── security.tf       # Security groups alb → app → db
├── iam.tf            # EC2 IAM role + instance profile (SSM)
├── compute.tf        # Launch template (AL2023, IMDSv2) + ASG + scaling (paid)
├── user_data.sh      # Boot script: Apache + 3-tier status page with DB check
├── docs/             # Images for this README
├── alb.tf            # Target group + ALB and listener         (paid)
├── database.tf       # RDS MySQL Multi-AZ                      (paid)
└── outputs.tf        # IDs and ALB DNS name
```

## Progress

- [x] VPC, 2 public + 2 private subnets across 2 AZs
- [x] Internet Gateway, public and private route tables
- [x] Security groups chained ALB → app → DB
- [x] DB subnet group for RDS
- [x] Remote state in S3 with versioning and locking
- [x] IAM role + instance profile for EC2
- [x] Launch template + Auto Scaling Group + target-tracking scaling policy
- [x] Application Load Balancer + target group
- [x] NAT Gateway per AZ for private subnet egress
- [x] RDS MySQL Multi-AZ
- [x] CI: `terraform fmt` / `validate` on GitHub Actions
- [ ] Full deployment test with `enable_paid_resources = true` (screenshot of the app behind the ALB)

## Usage

Prerequisites: Terraform ≥ 1.17, AWS CLI configured with credentials.

```bash
# 1. Create the state bucket (once)
cd bootstrap
terraform init
terraform apply
cd ..

# 2. Deploy the free foundation (VPC, subnets, SGs, IAM, launch template...)
terraform init
terraform plan
terraform apply

# 3. Deploy the full stack (NAT, ALB, ASG, RDS) — billed per hour
terraform apply -var="enable_paid_resources=true"
terraform output alb_dns_name   # open this URL in the browser

# 4. Remove the paid resources when finished
terraform apply -var="enable_paid_resources=false"
#    or tear everything down
terraform destroy
```

> The S3 bucket name must be globally unique: change it in `bootstrap/main.tf` and in the `backend "s3"` block of `providers.tf`.

## Estimated cost (eu-west-1)

| Component | Cost |
|---|---|
| VPC, subnets, IGW, route tables, security groups, DB subnet group | Free |
| S3 remote state (a few KB) | < $0.01 / month |
| 2× NAT Gateway + ALB + 2× t3.micro + RDS db.t3.micro Multi-AZ | ≈ $0.20–0.25 / hour while running |

## Author

**Juan Miguel Rodríguez** · [GitHub](https://github.com/jmrodriguez-garcia)
