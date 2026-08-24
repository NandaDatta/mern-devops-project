provider "aws" {
  region = var.aws_region
}

# ============================================
# 1. ECR REPOSITORIES (Container Registry)
# ============================================

resource "aws_ecr_repository" "backend" {
  name = "mern-backend"
  
  image_scanning_configuration {
    scan_on_push = true
  }
  
  tags = {
    Name        = "${var.project_name}-backend"
    Environment = var.environment
  }
}

resource "aws_ecr_repository" "frontend" {
  name = "mern-frontend"
  
  image_scanning_configuration {
    scan_on_push = true
  }
  
  tags = {
    Name        = "${var.project_name}-frontend"
    Environment = var.environment
  }
}

# ECR Lifecycle Policy - Keep only 5 latest images (save costs)
resource "aws_ecr_lifecycle_policy" "backend" {
  repository = aws_ecr_repository.backend.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 5 images"
      selection = {
        tagStatus     = "any"
        countType     = "imageCountMoreThan"
        countNumber   = 5
      }
      action = {
        type = "expire"
      }
    }]
  })
}

resource "aws_ecr_lifecycle_policy" "frontend" {
  repository = aws_ecr_repository.frontend.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 5 images"
      selection = {
        tagStatus     = "any"
        countType     = "imageCountMoreThan"
        countNumber   = 5
      }
      action = {
        type = "expire"
      }
    }]
  })
}

# ============================================
# 2. VPC & NETWORKING
# ============================================

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  
  tags = { 
    Name = "${var.project_name}-vpc"
    Environment = var.environment
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  
  tags = { 
    Name = "${var.project_name}-igw"
    Environment = var.environment
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_subnet" "public" {
  count = 2
  
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.${count.index}.0/24"
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true
  
  tags = { 
    Name = "${var.project_name}-subnet-${count.index}"
    Environment = var.environment
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  
  tags = { 
    Name = "${var.project_name}-rt"
    Environment = var.environment
  }
}

resource "aws_route_table_association" "public" {
  count = 2
  
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ============================================
# 3. SECURITY GROUP
# ============================================

resource "aws_security_group" "app" {
  vpc_id = aws_vpc.main.id
  name   = "${var.project_name}-sg"
  description = "Allow HTTP, Backend, and SSH traffic"
  
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "SSH (optional - remove if not needed)"
  }
  
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP - Frontend"
  }
  
  ingress {
    from_port   = 5000
    to_port     = 5000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Backend API"
  }
  
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  tags = { 
    Name = "${var.project_name}-sg"
    Environment = var.environment
  }
}

# ============================================
# 4. EC2 INSTANCE (Docker Host)
# ============================================

resource "aws_instance" "ecs" {
  ami           = data.aws_ami.amazon_linux_2.id
  instance_type = var.instance_type
  subnet_id     = aws_subnet.public[0].id
  key_name      = var.key_name
  
  vpc_security_group_ids = [aws_security_group.app.id]
  
  # IAM role for ECR access
  iam_instance_profile = aws_iam_instance_profile.ecs_profile.name
  
  user_data = <<-EOF
    #!/bin/bash
    # Update system
    yum update -y
    
    # Install Docker
    yum install -y docker git
    service docker start
    usermod -a -G docker ec2-user
    
    # Install AWS CLI v2
    curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
    unzip -q awscliv2.zip
    ./aws/install
    
    # Install Docker Compose (optional)
    curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    chmod +x /usr/local/bin/docker-compose
    
    # ECS Agent (for cluster management)
    docker run --name ecs-agent -d \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v /var/log/ecs:/log \
      -e ECS_CLUSTER=${var.project_name}-cluster \
      -e ECS_LOGLEVEL=info \
      amazon/amazon-ecs-agent:latest
  EOF
  
  tags = { 
    Name = "${var.project_name}-ecs-instance"
    Environment = var.environment
  }
}

# AMI Data Source
data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]
  
  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

# ============================================
# 5. IAM ROLE FOR EC2 (ECR Access)
# ============================================

resource "aws_iam_role" "ecs_instance_role" {
  name = "${var.project_name}-ecs-instance-role"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_policy_attachment" "ecs_instance_policy" {
  name       = "${var.project_name}-ecs-instance-policy"
  roles      = [aws_iam_role.ecs_instance_role.name]
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_instance_profile" "ecs_profile" {
  name = "${var.project_name}-ecs-instance-profile"
  role = aws_iam_role.ecs_instance_role.name
}

# Additional policy for ECR pull
resource "aws_iam_policy" "ecr_pull_policy" {
  name = "${var.project_name}-ecr-pull-policy"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage"
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecr_pull_attach" {
  role       = aws_iam_role.ecs_instance_role.name
  policy_arn = aws_iam_policy.ecr_pull_policy.arn
}

# ============================================
# 6. ELASTIC IP (Optional - for stable IP)
# ============================================

resource "aws_eip" "ecs" {
  instance = aws_instance.ecs.id
  domain   = "vpc"
  
  tags = { 
    Name = "${var.project_name}-eip"
    Environment = var.environment
  }
}

# ============================================
# 7. OUTPUTS
# ============================================

output "ec2_public_ip" {
  description = "Public IP of EC2 instance"
  value       = aws_eip.ecs.public_ip
}

output "ec2_public_dns" {
  description = "Public DNS of EC2 instance"
  value       = aws_eip.ecs.public_dns
}

output "backend_ecr_repository_url" {
  description = "ECR repository URL for backend"
  value       = aws_ecr_repository.backend.repository_url
}

output "frontend_ecr_repository_url" {
  description = "ECR repository URL for frontend"
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecr_registry_id" {
  description = "AWS Account ID (for ECR login)"
  value       = data.aws_caller_identity.current.account_id
}

# Data source for current account ID
data "aws_caller_identity" "current" {}