# Nginx-Verse Lab 3 — Netflix (Nginx) on ECS Fargate + ECR, with Terraform.
#
# What this creates:
#   - ECR repository            netflix-nginx
#   - CloudWatch log group      /ecs/netflix-nginx
#   - IAM task execution role   ecsTaskExecutionRole (pull image, write logs)
#   - ECS cluster               netflix-cluster
#   - ECS task definition       netflix-nginx (Fargate, 0.25 vCPU / 0.5 GB, port 80)
#   - ECS service               netflix-service
#   - Optional ALB              only when enable_alb = true (bills hourly)
#
# Order matters: Terraform creates an EMPTY ECR repository. The ECS task
# cannot start until an image is pushed. So:
#   1. terraform init && terraform apply
#   2. Push the image:  ../scripts/push-to-ecr.sh   (or the Jenkins pipeline)
#   3. Force a fresh deployment:
#        aws ecs update-service --cluster netflix-cluster \
#          --service netflix-service --force-new-deployment --region ap-south-1
#
# Pick ONE route for the AWS resources: this Terraform, OR the console
# steps in the README. Creating the same names both ways causes
# "already exists" errors unless you terraform import them.
#
# Cleanup: terraform destroy   (stops Fargate/ALB billing)

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# Use the account's default VPC and its subnets (public, so tasks can get
# a public IP and reach ECR without a NAT gateway).
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# ---------------------------------------------------------------- ECR ----
resource "aws_ecr_repository" "netflix" {
  name                 = "netflix-nginx"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  # Lab convenience: lets terraform destroy remove the repo with images.
  force_delete = true
}

# --------------------------------------------------------------- Logs ----
resource "aws_cloudwatch_log_group" "netflix" {
  name              = "/ecs/netflix-nginx"
  retention_in_days = 7
}

# ---------------------------------------------------------------- IAM ----
# The execution role is used by ECS itself (not your app) to pull the
# image from ECR and write container logs to CloudWatch.
resource "aws_iam_role" "ecs_task_execution" {
  name = "ecsTaskExecutionRole"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ---------------------------------------------------------------- ECS ----
resource "aws_ecs_cluster" "netflix" {
  name = "netflix-cluster"
}

resource "aws_security_group" "alb" {
  count = var.enable_alb ? 1 : 0

  name        = "netflix-alb-sg"
  description = "Allow HTTP from the internet to the Netflix ALB"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "ecs_tasks" {
  name        = "netflix-ecs-tasks-sg"
  description = "Allow HTTP to the Netflix ECS tasks"
  vpc_id      = data.aws_vpc.default.id

  # With an ALB, only the ALB may talk to tasks.
  # Without an ALB (cheap lab version), the task public IP is opened
  # directly so you can reach it in a browser.
  dynamic "ingress" {
    for_each = var.enable_alb ? [1] : []
    content {
      description     = "HTTP from the ALB only"
      from_port       = 80
      to_port         = 80
      protocol        = "tcp"
      security_groups = [aws_security_group.alb[0].id]
    }
  }

  dynamic "ingress" {
    for_each = var.enable_alb ? [] : [1]
    content {
      description = "HTTP from anywhere (lab, no ALB)"
      from_port   = 80
      to_port     = 80
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_task_definition" "netflix" {
  family                   = "netflix-nginx"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([{
    name      = "netflix-nginx"
    image     = "${aws_ecr_repository.netflix.repository_url}:${var.image_tag}"
    essential = true

    portMappings = [{
      containerPort = 80
      hostPort      = 80
      protocol      = "tcp"
    }]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.netflix.name
        "awslogs-region"        = var.region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

# ------------------------------------------------- Optional ALB (poster) --
resource "aws_lb" "netflix" {
  count = var.enable_alb ? 1 : 0

  name               = "netflix-alb"
  load_balancer_type = "application"
  subnets            = data.aws_subnets.default.ids
  security_groups    = [aws_security_group.alb[0].id]
}

resource "aws_lb_target_group" "netflix" {
  count = var.enable_alb ? 1 : 0

  name        = "netflix-tg"
  port        = 80
  protocol    = "HTTP"
  target_type = "ip" # Fargate tasks register by IP, not instance
  vpc_id      = data.aws_vpc.default.id

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  count = var.enable_alb ? 1 : 0

  load_balancer_arn = aws_lb.netflix[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.netflix[0].arn
  }
}

# ------------------------------------------------------------- Service ----
resource "aws_ecs_service" "netflix" {
  name            = "netflix-service"
  cluster         = aws_ecs_cluster.netflix.id
  task_definition = aws_ecs_task_definition.netflix.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = true
  }

  dynamic "load_balancer" {
    for_each = var.enable_alb ? [1] : []
    content {
      target_group_arn = aws_lb_target_group.netflix[0].arn
      container_name   = "netflix-nginx"
      container_port   = 80
    }
  }

  depends_on = [aws_lb_listener.http]
}
