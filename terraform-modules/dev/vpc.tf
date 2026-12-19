variable "vpc_cidr" {
  description = "CIDR block for the Dev VPC"
  type        = string
  default     = "10.0.0.0/16"
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)

  public_subnets       = ["10.0.1.0/24", "10.0.2.0/24"]
  private_app_subnets  = ["10.0.11.0/24", "10.0.12.0/24"]
  private_data_subnets = ["10.0.21.0/24", "10.0.22.0/24"]

  common_tags = {
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

# 1. VPC
resource "aws_vpc" "dev" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "dev-vpc"
  })
}

# 2. Internet Gateway
resource "aws_internet_gateway" "dev" {
  vpc_id = aws_vpc.dev.id

  tags = merge(local.common_tags, {
    Name = "dev-igw"
  })
}

# 3. Public Subnets (ALB & NAT Gateway)
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.dev.id
  cidr_block              = local.public_subnets[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "dev-public-${local.azs[count.index]}"
    Tier = "public"
  })
}

# 4. Private App Subnets (ECS Fargate)
resource "aws_subnet" "private_app" {
  count             = 2
  vpc_id            = aws_vpc.dev.id
  cidr_block        = local.private_app_subnets[count.index]
  availability_zone = local.azs[count.index]

  tags = merge(local.common_tags, {
    Name = "dev-private-app-${local.azs[count.index]}"
    Tier = "private-app"
  })
}

# 5. Isolated Private Data Subnets (Single-AZ RDS)
resource "aws_subnet" "private_data" {
  count             = 2
  vpc_id            = aws_vpc.dev.id
  cidr_block        = local.private_data_subnets[count.index]
  availability_zone = local.azs[count.index]

  tags = merge(local.common_tags, {
    Name = "dev-private-data-${local.azs[count.index]}"
    Tier = "private-data"
  })
}

# 6. Single NAT Gateway (in AZ 1 to keep dev costs low)
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "dev-nat-eip"
  })
}

resource "aws_nat_gateway" "dev" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = merge(local.common_tags, {
    Name = "dev-nat-gw"
  })

  depends_on = [aws_internet_gateway.dev]
}

# 7. Route Tables & Associations
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.dev.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.dev.id
  }

  tags = merge(local.common_tags, {
    Name = "dev-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private_app" {
  vpc_id = aws_vpc.dev.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.dev.id
  }

  tags = merge(local.common_tags, {
    Name = "dev-private-app-rt"
  })
}

resource "aws_route_table_association" "private_app" {
  count          = 2
  subnet_id      = aws_subnet.private_app[count.index].id
  route_table_id = aws_route_table.private_app.id
}

# Isolated route table: no 0.0.0.0/0 route (air-gapped from internet)
resource "aws_route_table" "private_data" {
  vpc_id = aws_vpc.dev.id

  tags = merge(local.common_tags, {
    Name = "dev-private-data-rt"
  })
}

resource "aws_route_table_association" "private_data" {
  count          = 2
  subnet_id      = aws_subnet.private_data[count.index].id
  route_table_id = aws_route_table.private_data.id
}

# 8. DB Subnet Group for RDS
resource "aws_db_subnet_group" "dev" {
  name       = "dev-db-subnet-group"
  subnet_ids = aws_subnet.private_data[*].id

  tags = merge(local.common_tags, {
    Name = "dev-db-subnet-group"
  })
}

# 9. Outputs for downstream ECS, ALB, and RDS modules
output "vpc_id" {
  value = aws_vpc.dev.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  value = aws_subnet.private_app[*].id
}

output "private_data_subnet_ids" {
  value = aws_subnet.private_data[*].id
}

output "db_subnet_group_name" {
  value = aws_db_subnet_group.dev.name
}
