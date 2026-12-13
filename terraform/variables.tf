variable "region" {
  description = "AWS region for ECR, ECS and logs. Keep it the same everywhere in this lab."
  type        = string
  default     = "ap-south-1"
}

variable "image_tag" {
  description = "Image tag in ECR that the ECS task definition runs."
  type        = string
  default     = "latest"
}

variable "desired_count" {
  description = "How many ECS tasks to run. 1 is cheapest; use 2 with the ALB version."
  type        = number
  default     = 1
}

variable "enable_alb" {
  description = "true = poster version with an Application Load Balancer (bills hourly). false = cheap version, reach the task by its public IP."
  type        = bool
  default     = false
}
