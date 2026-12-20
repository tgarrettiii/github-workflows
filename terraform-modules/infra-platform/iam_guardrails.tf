data "aws_caller_identity" "current" {}

variable "trusted_principal_arns" {
  description = "List of IAM User/Role ARNs (or GitHub OIDC role) allowed to assume this deployer role"
  type        = list(string)
  default     = []
}

# 1. IAM Role that Developers / App CI/CD assume to run Terraform in the App Repo
resource "aws_iam_role" "app_deployer" {
  name = "${var.environment}-app-terraform-deployer"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = length(var.trusted_principal_arns) > 0 ? var.trusted_principal_arns : ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${var.environment}-app-terraform-deployer"
  })
}

# 2. Permissions Policy (Zero Network/Security Group Write Access)
resource "aws_iam_policy" "app_deployer_policy" {
  name        = "${var.environment}-app-terraform-deployer-policy"
  description = "Least-privilege guardrails for managing RDS, ECR, and ECS services in ${var.environment}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # A. Read-only access to this environment's Platform State + Full access to its App State
      {
        Sid    = "ReadPlatformState"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an",
          "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/platform/${var.environment}.tfstate"
        ]
      },
      {
        Sid    = "ManageAppState"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/${var.environment}-app/*"
      },

      # B. Manage RDS Databases & Snapshots
      {
        Sid    = "ManageRDS"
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

      # C. Manage ECS Services, Task Definitions, Auto Scaling & Alarms
      {
        Sid    = "ManageECS"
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
          "application-autoscaling:RegisterScalableTarget",
          "application-autoscaling:DeregisterScalableTarget",
          "application-autoscaling:PutScalingPolicy",
          "application-autoscaling:DeleteScalingPolicy",
          "application-autoscaling:Describe*",
          "cloudwatch:PutMetricAlarm",
          "cloudwatch:DeleteAlarms",
          "cloudwatch:DescribeAlarms"
        ]
        Resource = "*"
      },

      # D. Manage ALB Target Groups & Listener Rules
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

      # E. Manage Per-Service ECR Repositories & Image Pushes scoped to this environment
      {
        Sid      = "ECRAuthToken"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ManageServiceECR"
        Effect = "Allow"
        Action = [
          "ecr:CreateRepository",
          "ecr:DeleteRepository",
          "ecr:DescribeRepositories",
          "ecr:DescribeImages",
          "ecr:ListImages",
          "ecr:ListTagsForResource",
          "ecr:TagResource",
          "ecr:UntagResource",
          "ecr:PutLifecyclePolicy",
          "ecr:GetLifecyclePolicy",
          "ecr:DeleteLifecyclePolicy",
          "ecr:PutImageScanningConfiguration",
          "ecr:SetRepositoryPolicy",
          "ecr:GetRepositoryPolicy",
          "ecr:DeleteRepositoryPolicy",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchDeleteImage"
        ]
        Resource = "arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/${var.environment}_*"
      },

      # F. Read-Only Network Metadata (allows attaching pre-created Subnets & Security Groups)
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

      # G. Secrets Manager & CloudWatch Logs
      {
        Sid    = "ManageSecretsAndLogs"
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

      # H. Allow passing this environment's shared ECS Execution Role + AWS Service-Linked Roles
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
              format("%s.%s", "rds", "amazonaws.com"),
              format("%s.%s", "ecs", "amazonaws.com"),
              format("%s.%s", "application-autoscaling", "amazonaws.com")
            ]
          }
        }
      },

      # I. Explicit Guardrail: Never allow modifying/deleting VPC, Security Groups, ALB, Route 53, or Platform State
      {
        Sid    = "DenyCorePlatformAndFirewallModifications"
        Effect = "Deny"
        Action = [
          "ec2:CreateSecurityGroup",
          "ec2:DeleteSecurityGroup",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:UpdateSecurityGroupRuleDescriptionsIngress",
          "ec2:UpdateSecurityGroupRuleDescriptionsEgress",
          "ec2:ModifySecurityGroupRules",
          "ec2:*NetworkAcl*",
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
        Resource = "arn:aws:s3:::tfstate-596144666371-596144666371-us-west-2-an/platform/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "app_deployer_attach" {
  role       = aws_iam_role.app_deployer.name
  policy_arn = aws_iam_policy.app_deployer_policy.arn
}

output "app_deployer_role_arn" {
  description = "IAM Role ARN for developers/CI to assume in the App Terraform repo"
  value       = aws_iam_role.app_deployer.arn
}