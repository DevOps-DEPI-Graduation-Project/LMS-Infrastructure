output "github_oidc_provider_arn" {
  description = "GitHub Actions OIDC provider ARN"
  value       = aws_iam_openid_connect_provider.github.arn
}

output "github_role_arns" {
  description = "IAM role ARNs for GitHub Actions repositories"
  value = {
    for name, role in aws_iam_role.github_actions :
    name => role.arn
  }
}

output "eks_cluster_role_arn" {
  description = "EKS cluster IAM role ARN"
  value       = aws_iam_role.eks_cluster.arn
}

output "eks_node_role_arn" {
  description = "EKS worker node IAM role ARN"
  value       = aws_iam_role.eks_node.arn
}

output "eks_vpc_cni_role_arn" {
  description = "EKS VPC CNI Pod Identity role ARN"
  value       = aws_iam_role.eks_vpc_cni.arn
}

output "github_infrastructure_role_arn" {
  description = "IAM role ARN for infrastructure repository GitHub Actions"
  value       = aws_iam_role.github_infrastructure.arn
}
