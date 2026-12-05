output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "availability_zones" {
  value = module.vpc.availability_zones
}



output "ecr_repository_urls" {
  description = "ECR repository URLs"
  value       = module.ecr.repository_urls
}


output "eks_cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "EKS Kubernetes API endpoint"
  value       = module.eks.cluster_endpoint
}

output "eks_node_group_name" {
  description = "EKS managed node group name"
  value       = module.eks.node_group_name
}

output "rds_endpoint" {
  description = "LMS RDS MySQL endpoint"
  value       = module.rds.db_instance_endpoint
}

output "rds_address" {
  description = "LMS RDS hostname"
  value       = module.rds.db_instance_address
}

output "rds_port" {
  description = "LMS RDS MySQL port"
  value       = module.rds.db_instance_port
}

output "rds_database_name" {
  description = "LMS database name"
  value       = module.rds.database_name
}

output "rds_master_user_secret_arn" {
  description = "Secrets Manager ARN for RDS master credentials"
  value       = module.rds.master_user_secret_arn
}

output "vpc_id_for_lbc" {
  description = "VPC ID to pass to the AWS Load Balancer Controller"
  value       = module.vpc.vpc_id
}

output "app_secret_names" {
  value = module.workload_identity.backend_secret_names
}

output "gitops_git_creds_secret_name" {
  description = "Put the GitHub PAT JSON here (see README)"
  value       = module.workload_identity.gitops_git_creds_secret_name
}

output "pod_identity_role_arns" {
  value = module.workload_identity.pod_identity_role_arns
}
