output "cluster_name" {
  description = "EKS cluster name."
  value       = module.cluster.name
}

output "cluster_endpoint" {
  description = "EKS API endpoint (private by default)."
  value       = module.cluster.endpoint
}

output "artifact_bucket" {
  description = "Private S3 bucket used by the example workload."
  value       = module.artifact_store.bucket_name
}

output "workload_identity_role" {
  description = "IAM role associated with the portfolio/artifact-api Kubernetes service account."
  value       = module.artifact_store.role_arn
}

output "kubeconfig_command" {
  description = "Run from an authorized network with credentials for the configured admin role."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.cluster.name} --role-arn ${var.admin_role_arn}"
}
