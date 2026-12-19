data "aws_caller_identity" "current" {}

variable "dev_trusted_principal_arns" {
  description = "List of IAM User/Role ARNs (or GitHub OIDC role) allowed to assume this dev deployer role"
  type        = list(string)
  default     = [] # Populate with your developer IAM role/user ARNs or account root
}

# 1. IAM Role that Developers / Dev CI/CD assume to run Terraform in the App Repo
resource "aws_iam_role" "dev_app_deployer" {
  name = "dev-app-terraform-deployer"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = length(var.dev_trusted_principal_arns) > 0 ? var.dev_trusted_principal_arns : ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "dev-app-terraform-deployer"
  })
}

# 2. Permissions Policy (Allows App & RDS Terraform; Denies Core Network/Platform Changes)
resource "aws_iam_policy" "dev_app_deployer_policy" {
  name        = "dev-app-terraform-deployer-policy"
  description = "Least-privilege guardrails for developers managing RDS and ECS services in dev"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # A. Read-only access to Platform Remote State + Full access to App Remote State in S3
      {
        Sid    = "ReadPlatformState"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an",
          "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/ecs-dev/*"
        ]
      },
      {
        Sid    = "ManageDevAppState"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/dev-app/*"
      },

      # B. Manage RDS Databases & Snapshots
      {
        Sid    = "ManageDevRDS"
        Effect = "Allow"
        Action = [
          "rds:CreateDBInstance",
          "rds:ModifyDBInstance",
          "rds:DeleteDBInstance",
          "rds:RebootDBInstance",
          "rds:Describe*",
          "rds:ListTagsForResource",
          "rds:AddTagsToResource",
          "rds:RemoveTagsFromResource",
          "rds:CreateDBSnapshot",
          "rds:DeleteDBSnapshot",
          "rds:RestoreDBInstanceFromDBSnapshot",
          "rds:RestoreDBInstanceToPointInTime",
          "rds:CreateDBParameterGroup",
          "rds:ModifyDBParameterGroup",
          "rds:DeleteDBParameterGroup"
        ]
        Resource = "*"
      },

      # C. Manage ECS Services & Task Definitions
      {
        Sid    = "ManageDevECS"
        Effect = "Allow"
        Action = [
          "ecs:CreateService",
          "ecs:UpdateService",
          "ecs:DeleteService",
          "ecs:RegisterTaskDefinition",
          "ecs:DeregisterTaskDefinition",
          "ecs:Describe*",
          "ecs:List*",
          "ecs:TagResource",
          "ecs:UntagResource",
          "ecs:ExecuteCommand"
        ]
        Resource = "*"
      },

      # D. Manage ALB Target Groups & Listener Rules (not the ALB itself)
      {
        Sid    = "ManageTargetGroupsAndRules"
        Effect = "Allow"
        Action = [
          "elasticloadbalancing:CreateTargetGroup",
          "elasticloadbalancing:ModifyTargetGroup",
          "elasticloadbalancing:ModifyTargetGroupAttributes",
          "elasticloadbalancing:DeleteTargetGroup",
          "elasticloadbalancing:CreateRule",
          "elasticloadbalancing:ModifyRule",
          "elasticloadbalancing:DeleteRule",
          "elasticloadbalancing:Describe*",
          "elasticloadbalancing:AddTags",
          "elasticloadbalancing:RemoveTags"
        ]
        Resource = "*"
      },

      # E. Read VPC/Subnets & Manage Security Groups strictly inside Dev VPC
      {
        Sid    = "ReadNetworkMetadata"
        Effect = "Allow"
        Action = [
          "ec2:DescribeVpcs",
          "ec2:DescribeSubnets",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeSecurityGroupRules",
          "ec2:DescribeAvailabilityZones",
          "ec2:DescribeNetworkInterfaces"
        ]
        Resource = "*"
      },
      {
        Sid    = "ManageSecurityGroupsInDevVPC"
        Effect = "Allow"
        Action = [
          "ec2:CreateSecurityGroup",
          "ec2:DeleteSecurityGroup",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:CreateTags"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "ec2:Vpc" = aws_vpc.dev.arn
          }
        }
      },

      # F. Secrets Manager (for RDS auto-managed password) & CloudWatch Logs
      {
        Sid    = "ManageDevSecretsAndLogs"
        Effect = "Allow"
        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:UpdateSecret",
          "secretsmanager:DeleteSecret",
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:TagResource",
          "kms:CreateGrant",
          "kms:DescribeKey",
          "logs:CreateLogGroup",
          "logs:DeleteLogGroup",
          "logs:PutRetentionPolicy",
          "logs:DescribeLogGroups",
          "logs:TagResource"
        ]
        Resource = "*"
      },

      # G. Allow passing the shared ECS Execution Role + AWS Service-Linked Roles
      {
        Sid    = "PassECSExecutionRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          aws_iam_role.ecs_task_execution_role.arn
        ]
      },
      {
        Sid    = "AllowServiceLinkedRoles"
        Effect = "Allow"
        Action = "iam:CreateServiceLinkedRole"
        Resource = "*"
        Condition = {
          StringEquals = {
            "iam:AWSServiceName" = [
              "https://amazonaws.com",
              "https://amazonaws.com"
            ]
          }
        }
      },

      # H. Explicit Guardrail: Never allow modifying/deleting core VPC, ALB, Route 53, or Platform State
      {
        Sid    = "DenyCorePlatformModifications"
        Effect = "Deny"
        Action = [
          "ec2:DeleteVpc",
          "ec2:ModifyVpcAttribute",
          "ec2:DeleteSubnet",
          "ec2:CreateSubnet",
          "ec2:DeleteNatGateway",
          "ec2:CreateNatGateway",
          "ec2:DeleteInternetGateway",
          "ec2:DetachInternetGateway",
          "ec2:DeleteRouteTable",
          "ec2:ReplaceRoute",
          "ec2:DeleteRoute",
          "elasticloadbalancing:DeleteLoadBalancer",
          "elasticloadbalancing:DeleteListener",
          "route53:*",
          "acm:*"
        ]
        Resource = "*"
      },
      {
        Sid    = "DenyOverwritingPlatformState"
        Effect = "Deny"
        Action = [
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/ecs-dev/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "dev_app_deployer_attach" {
  role       = aws_iam_role.dev_app_deployer.name
  policy_arn = aws_iam_policy.dev_app_deployer_policy.arn
}

output "dev_app_deployer_role_arn" {
  description = "IAM Role ARN for developers/CI to assume in the App Terraform repo"
  value       = aws_iam_role.dev_app_deployer.arn
}