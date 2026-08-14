variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "state_bucket_name" {
  description = "Globally unique bucket name for Project Bedrock Terraform state."
  type        = string
}

variable "github_owner" {
  description = "GitHub username or organization that owns the repository."
  type        = string
}

variable "github_repository" {
  description = "Repository whose main branch may deploy Project Bedrock."
  type        = string
}

