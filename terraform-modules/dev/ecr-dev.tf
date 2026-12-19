# 1. ECR Repository
resource "aws_ecr_repository" "dev_repository" {
  name                 = "dev-repository"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(local.common_tags, {
    Name = "dev-repository"
  })
}

# 2. Lifecycle Policy (keeps only the 5 most recent images)
resource "aws_ecr_lifecycle_policy" "dev_repository_policy" {
  repository = aws_ecr_repository.dev_repository.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep only the last 5 images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 5
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# 3. Repository URL Output
output "ecr_repository_url" {
  description = "Docker repository URL for pushing images"
  value       = aws_ecr_repository.dev_repository.repository_url
}