locals {
  cluster_name = "project-bedrock-cluster"
  common_tags = {
    Project = "tinyuka-2025-capstone"
  }
  assets_bucket_name = "bedrock-assets-${var.student_suffix}"
}

