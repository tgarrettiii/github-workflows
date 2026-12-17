# 1. Create the ECR Repository
resource "aws_ecr_repository" "dev_repository" {
  name                 = "dev_repository"
  image_tag_mutability = "MUTABLE" # Allows overwriting the 'latest' tag
  force_delete         = true      # Lets 'terraform destroy' delete it even if images are inside

  image_scanning_configuration {
    scan_on_push = true # Automatically scans images for vulnerabilities on push
  }
}

# 2. Cleanup Policy (Prevents paying for old, unused images)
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

# 3. Output the Repository URL so you don't have to look it up in the console
output "ecr_repository_url" {
  description = "The URL to push your Docker images to"
  value       = aws_ecr_repository.dev_repository.repository_url
}
