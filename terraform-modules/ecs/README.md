# Microservice Application Template (Quarkus + ECS Fargate + RDS)

Generic application repository template that automatically provisions its own AWS infrastructure (ECR repository, ALB target group & routing rule, ECS Fargate service, and optional PostgreSQL RDS database) and deploys via GitHub Actions across **`dev`**, **`qa`**, and **`prod`**.

## Repository Structure

```text
├── .github/
│   └── workflows/
│       └── ci-cd.yml          # Runs Terraform (plan on PR, apply on main) then builds & deploys Java 21
├── src/
│   └── main/
│       ├── docker/
│       │   └── Dockerfile.jvm # Quarkus container build (exposes port 8080)
│       ├── java/              # Application source code
│       └── resources/
│           └── application.properties
├── pom.xml
└── terraform/
    ├── provider.tf            # AWS provider & S3 remote state backend (<env>-app/<service_name>.tfstate)
    ├── variables.tf           # Configurable service inputs (ports, routes, health check, DB toggle)
    ├── platform_data.tf       # Reads shared VPC, ALB, ECS cluster & SG outputs from infra-platform
    ├── rds.tf                 # Per-service PostgreSQL RDS instance (Single-AZ in dev/qa, Multi-AZ in prod)
    └── microservice.tf        # Per-service ECR repo, ALB Target Group & Listener Rule, ECS Task & Service
```

---

## Onboarding a New Microservice

1. **Copy this template** into your new GitHub repository. The repository name is automatically used as `service_name` in CI/CD.
2. **Ensure `infra-platform` is already deployed** for the target environment (`platform/dev.tfstate`, `qa.tfstate`, or `prod.tfstate`).
3. **Update routing & health check variables** in `terraform/variables.tf` if multiple services share the same ALB:
   * `route_paths`: Change from `["/*"]` to a unique path prefix such as `["/api/orders/*"]`.
   * `listener_priority`: Assign a unique integer (`1`–`50000`, e.g., `100`, `200`, `300`) not used by another service on the same ALB.
   * `health_check_path`: Defaults to `"/q/health"` (requires `quarkus-smallrye-health`) or update to an endpoint returning HTTP `200`.
   * `create_database`: Set to `false` if this service is stateless and does not need an RDS database.
4. **Configure GitHub Repository Secrets:**
   * `AWS_ACCESS_KEY_ID`
   * `AWS_SECRET_ACCESS_KEY`

---

## Quarkus Database Configuration

When `create_database = true`, ECS Fargate automatically injects the RDS endpoint and AWS Secrets Manager credentials into your container as environment variables at runtime:

| Environment Variable | Source | Example Value |
| :--- | :--- | :--- |
| `DB_HOST` | RDS Instance Endpoint | `https://amazonaws.com` |
| `DB_PORT` | Static PostgreSQL Port | `5432` |
| `DB_NAME` | `var.db_name` | `appdb` |
| `DB_USER` | AWS Secrets Manager | `dbadmin` |
| `DB_PASSWORD` | AWS Secrets Manager | *(auto-generated & rotated by AWS)* |

Add these properties to `src/main/resources/application.properties` so Quarkus connects automatically:

```properties
quarkus.datasource.db-kind=postgresql
quarkus.datasource.username=\${DB_USER:postgres}
quarkus.datasource.password=\${DB_PASSWORD:postgres}
quarkus.datasource.jdbc.url=jdbc:postgresql://\${DB_HOST:localhost}:\({DB_PORT:5432}/\){DB_NAME:appdb}
```

---

## CI/CD Pipeline (`.github/workflows/ci-cd.yml`)

* **Pull Request to `main`:** Runs `terraform plan` (read-only diff) and executes Maven JUnit tests without deploying.
* **Merge / Push to `main`:** Applies Terraform changes to `dev` first, then builds the Java 21 container, pushes `:latest` to `<env>_<service_name>` in ECR, and triggers a rolling ECS Fargate deployment.
* **Manual Promotion (`workflow_dispatch`):** Go to **Actions → Application CI/CD → Run workflow** and select **`dev`**, **`qa`**, or **`prod`** from the dropdown to deploy to higher environments.

---

## Running Terraform Manually (Local CLI)

If you need to inspect or apply infrastructure changes locally from inside the `terraform/` directory:

```bash
cd terraform

# Replace <env> (dev, qa, prod) and <service-name> (your GitHub repo name)
terraform init -reconfigure -backend-config="key=<env>-app/<service-name>.tfstate"

terraform plan \
  -var="environment=<env>" \
  -var="service_name=<service-name>"

terraform apply \
  -var="environment=<env>" \
  -var="service_name=<service-name>"
```
