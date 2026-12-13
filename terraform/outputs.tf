output "ecr_repository_url" {
  description = "Push the Netflix image to this ECR repository URL."
  value       = aws_ecr_repository.netflix.repository_url
}

output "ecs_cluster_name" {
  description = "ECS cluster name."
  value       = aws_ecs_cluster.netflix.name
}

output "ecs_service_name" {
  description = "ECS service name."
  value       = aws_ecs_service.netflix.name
}

output "alb_dns_name" {
  description = "Open this in a browser when enable_alb = true. Empty in the cheap no-ALB version; use the task public IP instead."
  value       = var.enable_alb ? "http://${aws_lb.netflix[0].dns_name}" : "ALB disabled (enable_alb = false) - use the ECS task public IP"
}
