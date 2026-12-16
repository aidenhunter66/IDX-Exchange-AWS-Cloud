provider "aws" { region = "us-east-1" }

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name            = "training-vpc-tf"
  cidr            = "10.1.0.0/16"
  azs             = ["us-east-1a", "us-east-1b"]
  public_subnets  = ["10.1.1.0/24", "10.1.2.0/24"]
  private_subnets = ["10.1.101.0/24", "10.1.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true
}

resource "aws_security_group" "property_api" {
  name   = "property-api-task-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_cluster" "training" {
  name = "training-cluster"

  # Off by default; without it the ECS CPU metric has no data (Week 11 debug lab)
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_iam_role" "ecs_execution" {
  name = "ecs-task-execution-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_ecs_task_definition" "property_api" {
  family                   = "property-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn
  container_definitions = jsonencode([{
    name         = "property-api"
    image        = "${aws_ecr_repository.property_api.repository_url}:latest"
    essential    = true
    portMappings = [{ containerPort = 8080, hostPort = 8080 }]
    environment  = [{ name = "TABLE_NAME", value = aws_dynamodb_table.properties.name }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.property_api.name
        awslogs-region        = "us-east-1"
        awslogs-stream-prefix = "property-api"
      }
    }
  }])
}

resource "aws_ecs_service" "property_api" {
  name            = "property-api-service"
  cluster         = aws_ecs_cluster.training.id
  task_definition = aws_ecs_task_definition.property_api.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.property_api.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.property_api.arn
    container_name   = "property-api"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener.http]
}

resource "aws_security_group" "alb" {
  name   = "property-api-alb-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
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

resource "aws_lb" "property_api" {
  name               = "property-api-alb"
  load_balancer_type = "application"
  subnets            = module.vpc.public_subnets
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "property_api" {
  name        = "property-api-tg"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id

  # Stop sending to a dying task after 30s instead of the default 300s
  deregistration_delay = 30

  # A new task counts as healthy after 2 passes 10s apart (~20s) instead of 5 x 30s (~2.5 min)
  health_check {
    path                = "/health"
    interval            = 10
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.property_api.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.property_api.arn
  }
}

output "alb_dns" {
  value = aws_lb.property_api.dns_name
}

resource "aws_ecr_repository" "property_api" { //lets terraform destroy remove the repo when when it still has images in it
  name         = "property-api"
  force_delete = true
}

resource "aws_dynamodb_table" "properties" {
  name         = "Properties"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "L_ListingID"

  attribute {
    name = "L_ListingID"
    type = "S"
  }

  # Continuous backups: the table can be restored to any second in the last 35 days
  point_in_time_recovery {
    enabled = true
  }
}

# Load the listings so a fresh rebuild has data
resource "aws_dynamodb_table_item" "properties" {
  for_each   = { for item in jsondecode(file("${path.module}/properties.json")) : item.L_ListingID.S => item }
  table_name = aws_dynamodb_table.properties.name
  hash_key   = aws_dynamodb_table.properties.hash_key
  item       = jsonencode(each.value)
}

# The role the app itself runs as (separate from the execution role, which only pulls the image)
resource "aws_iam_role" "ecs_task" {
  name = "property-api-task-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "ecs_task_dynamodb" {
  role = aws_iam_role.ecs_task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:GetItem", "dynamodb:Scan"]
      Resource = aws_dynamodb_table.properties.arn
    }]
  })
}

# ---------- Observability (Week 11, now in Terraform) ----------

variable "alert_email" {
  description = "Email address that receives alarm notifications (set in terraform.tfvars, which is gitignored)"
  type        = string
}

resource "aws_cloudwatch_log_group" "property_api" {
  name              = "/ecs/property-api"
  retention_in_days = 7
}

resource "aws_sns_topic" "alerts" {
  name = "training-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "high-cpu-property-api"
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 70
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    ClusterName = aws_ecs_cluster.training.name
    ServiceName = aws_ecs_service.property_api.name
  }
}

resource "aws_cloudwatch_dashboard" "training" {
  dashboard_name = "training-dashboard"
  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "ECS CPU Utilization"
          region  = "us-east-1"
          stat    = "Average"
          period  = 60
          metrics = [["AWS/ECS", "CPUUtilization", "ServiceName", aws_ecs_service.property_api.name, "ClusterName", aws_ecs_cluster.training.name]]
          annotations = {
            horizontal = [{ label = "Alarm threshold", value = 70 }]
          }
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "ALB requests & healthy tasks"
          region = "us-east-1"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.property_api.arn_suffix, { stat = "Sum" }],
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.property_api.arn_suffix, "LoadBalancer", aws_lb.property_api.arn_suffix, { stat = "Minimum", yAxis = "right" }]
          ]
        }
      }
    ]
  })
}

# ---------- CI/CD identity (Week 10, now in Terraform) ----------





resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["ab9d0263244dd0326eb67015705a667e79cfe998"]
}

# Only workflows in this one repo can assume this role (no long-lived keys in GitHub)
resource "aws_iam_role" "github_actions" {
  name = "github-actions-deploy-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = "repo:aidenhunter66@184317318/IDX-Exchange-AWS-Cloud@1382585146:*" }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "github_actions_ecr" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser"
}

resource "aws_iam_role_policy_attachment" "github_actions_ecs" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonECS_FullAccess"
}
