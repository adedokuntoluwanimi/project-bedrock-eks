variable "aws_region" {
  description = "AWS region for all Project Bedrock resources."
  type        = string
  default     = "us-east-1"
}

variable "student_suffix" {
  description = "Lowercase, globally unique suffix used in the assets bucket name."
  type        = string
  default     = "alts-soe-tin-025-0089"
}

variable "budget_alert_email" {
  description = "Email address for the monthly Project Bedrock budget alert."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_alert_email))
    error_message = "budget_alert_email must be a valid email address."
  }
}

variable "vpc_cidr" {
  description = "CIDR range for the Project Bedrock VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "eks_version" {
  description = "EKS Kubernetes version. Confirm it is actively supported before deployment."
  type        = string
  default     = "1.31"
}

