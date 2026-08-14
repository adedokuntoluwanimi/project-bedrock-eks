output "cluster_endpoint" {
  value       = module.eks.cluster_endpoint
  description = "EKS API endpoint."
}

output "cluster_name" {
  value       = module.eks.cluster_name
  description = "EKS cluster name."
}

output "region" {
  value       = var.aws_region
  description = "AWS region."
}

output "vpc_id" {
  value       = module.vpc.vpc_id
  description = "Project Bedrock VPC ID."
}

output "assets_bucket_name" {
  value       = aws_s3_bucket.assets.bucket
  description = "Private S3 bucket for marketing assets."
}

