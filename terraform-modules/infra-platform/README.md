# AWS Platform Infrastructure (`infra-platform`)

Shared AWS networking, load balancing, container orchestration, security groups, and IAM guardrails managed via Terraform across **`dev`**, **`qa`**, and **`prod`**.
```text
================================================================================
                        AWS ACCOUNT (us-west-2)
   Platform State: platform/<env>.tfstate  |  App State: <env>-app/<svc>.tfstate
================================================================================

  [ Public Internet / Users ]
       │               ▲
       ▼ (HTTP :80)    │ (Outbound only: ECR / Secrets / Logs)
┌──────┼───────────────┼───────────────────────────────────────────────────────┐
│  VPC: <env>-vpc (10.0.0.0/16 dev | 10.1.0.0/16 qa | 10.2.0.0/16 prod)        │
│      │               │                                                       │
│  ┌───┼───────────────┼────────────────────────────────────────────────────┐  │
│  │ TIER 1: PUBLIC SUBNETS (AZ-1 & AZ-2)                 [infra-platform]  │  │
│  │   ▼               │                                                    │  │
│  │   [ Internet Gateway (<env>-igw) ]                                     │  │
│  │          │        ▲                                                    │  │
│  │          ▼        │ (Outbound NAT translation; blocks inbound)         │  │
│  │   [ ALB: <env>-alb ]               [ NAT Gateway(s) ]                  │  │
│  │   SG: <env>-alb-sg (:80)           (1 in dev/qa | 2 Multi-AZ in prod)  │  │
│  └──────────┼────────────────────────────────▲────────────────────────────┘  │
│             │ (HTTP :8080 / :80)             │                               │
│             │                                │ (0.0.0.0/0 -> NAT GW)         │
│  ┌──────────┼────────────────────────────────┼────────────────────────────┐  │
│  │ TIER 2: PRIVATE APP SUBNETS (AZ-1 & AZ-2) │          [infra-platform]  │  │
│  │          ▼                                │                            │  │
│  │   [ ECS Cluster: <env>-cluster ]          │                            │  │
│  │    └─ Fargate Service (<service_name>) ───┘           [service repo]   │  │
│  │       • Target Group + Listener Rule                  [service repo]   │  │
│  │       • Application Auto Scaling (CPU/Mem)            [service repo]   │  │
│  │         └─ dev/qa: 1 task | prod: 2 -> 6 tasks                         │  │
│  └──────────┼─────────────────────────────────────────────────────────────┘  │
│             │ (PostgreSQL :5432)                                             │
│             ▼                                                                │
│  ┌────────────────────────────────────────────────────────────────────────┐  │
│  │ TIER 3: ISOLATED PRIVATE DATA SUBNETS (AZ-1 & AZ-2)  [infra-platform]  │  │
│  │                                                                        │  │
│  │   [ DB Subnet Group: <env>-db-subnet-group ]                           │  │
│  │    └─ RDS PostgreSQL (<env>-<service>-db) [Optional]  [service repo]   │  │
│  └────────────────────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────────────┘

  SHARED PLATFORM SERVICES                                [infra-platform]
  ┌──────────────────────────────────┐  ┌─────────────────────────────────────┐
  │ IAM & Secrets                    │  │ Observability & DNS                 │
  │ • <env>-ecs-task-execution-role  │  │ • CloudWatch Logs: /ecs/<env>-task  │
  │ • Secrets Manager read (rds!*)   │  │ • SNS Topic: <env>-platform-alerts  │
  │ • <env>-app-terraform-deployer   │  │ • ALB 5XX Alarm (Service alarms in  │
  │   (Allows ECS + AutoScaling IAM) │  │   service repo publish to SNS)      │
  └──────────────────────────────────┘  │ • Route 53 Private Zone:            │
                                        │   app.<env>.internal -> <env>-alb   │
                                        └─────────────────────────────────────┘
```
## Repository Structure

```text
├── provider.tf              # Terraform & AWS provider setup + S3 remote state backend
├── variables.tf             # Environment validation, CIDR, and naming variables
├── vpc.tf                   # 3-tier VPC (Public, Private App, Isolated Data), IGW, NAT, DB Subnet Group
├── alb.tf                   # Application Load Balancer, HTTP listener, Route 53 Private Hosted Zone
├── security_groups.tf       # Centralized ALB, ECS task, and RDS security groups
├── ecs.tf                   # Shared ECS cluster, CloudWatch log group, task execution & secrets IAM roles
├── ecr.tf                   # Environment ECR repository with image scanning & 5-image lifecycle cleanup
├── iam_dev_guardrails.tf    # Least-privilege IAM role for application teams to deploy RDS & ECS services
└── environments/
    ├── dev.tfvars           # 10.0.0.0/16 | Single NAT | Container Insights disabled
    ├── qa.tfvars            # 10.1.0.0/16 | Single NAT | Container Insights disabled
    └── prod.tfvars          # 10.2.0.0/16 | Multi-AZ NAT | Container Insights enabled | 30-day logs
```

---

## Prerequisites

1. **Terraform** `>= 1.10.0` installed (required for native S3 state locking via `use_lockfile = true`).
2. **AWS CLI** configured with credentials that have administrative permissions to provision platform infrastructure.
3. **S3 State Bucket** (`tfstate-596144666371-596144666371-us-west-2-an`) accessible in `us-west-2`.

---

## Deploying Each Environment

Because each environment uses its own isolated S3 state file, always run **`terraform init -reconfigure`** with the environment's `-backend-config` key before running `plan` or `apply`.

### 1. Development (`dev`)
* **VPC CIDR:** `10.0.0.0/16`
* **NAT Gateways:** 1 (single AZ)

```bash
terraform init -reconfigure -backend-config="key=platform/dev.tfstate"
terraform plan -var-file="environments/dev.tfvars"
terraform apply -var-file="environments/dev.tfvars"
```
*(Note: If you initially bootstrapped `dev` under `ecs-dev/ecr-dev.tfstate`, pass `-backend-config="key=ecs-dev/ecr-dev.tfstate"` instead.)*

---

### 2. Quality Assurance (`qa`)
* **VPC CIDR:** `10.1.0.0/16`
* **NAT Gateways:** 1 (single AZ)

```bash
terraform init -reconfigure -backend-config="key=platform/qa.tfstate"
terraform plan -var-file="environments/qa.tfvars"
terraform apply -var-file="environments/qa.tfvars"
```

---

### 3. Production (`prod`)
* **VPC CIDR:** `10.2.0.0/16`
* **NAT Gateways:** 2 (high availability across 2 AZs)
* **Extras:** ECS Container Insights enabled, 30-day CloudWatch log retention, ECR `force_delete` disabled

```bash
terraform init -reconfigure -backend-config="key=platform/prod.tfstate"
terraform plan -var-file="environments/prod.tfvars"
terraform apply -var-file="environments/prod.tfvars"
```

---

## Verifying Outputs & Handoff to App Repos

After `terraform apply` completes, view the exported outputs that application repositories (`rds.tf` and `microservice.tf`) consume via `terraform_remote_state`:

```bash
terraform output
```

Key outputs exported per environment:
* `vpc_id`, `private_app_subnet_ids`, `db_subnet_group_name`
* `alb_dns_url`, `alb_http_listener_arn`, `private_app_hostname`
* `ecs_cluster_id`, `ecs_execution_role_arn`, `ecs_log_group_name`
* `ecs_tasks_security_group_id`, `rds_security_group_id`
* `ecr_repository_url`
* `app_deployer_role_arn`

---

## Destroying an Environment

> **Warning:** Destroy any application-level stacks (`<env>-app/terraform.tfstate`) **first** before tearing down the platform layer, otherwise active RDS instances or ECS services will block VPC/subnet deletion.

```bash
# Replace <env> with dev, qa, or prod
terraform init -reconfigure -backend-config="key=platform/<env>.tfstate"
terraform destroy -var-file="environments/<env>.tfvars"
```
