output "backend_secret_names" {
  description = "Secrets Manager secrets consumed by the backend"
  value = {
    infra = aws_secretsmanager_secret.backend_infra.name
    email = aws_secretsmanager_secret.backend_email.name
  }
}

output "gitops_git_creds_secret_name" {
  description = "Secrets Manager secret to fill with the GitHub PAT"
  value       = aws_secretsmanager_secret.gitops_git_creds.name
}

output "pod_identity_role_arns" {
  value = {
    backend              = aws_iam_role.backend.arn
    external_secrets     = aws_iam_role.external_secrets.arn
    ecr_credentials_sync = aws_iam_role.ecr_credentials_sync.arn
    load_balancer_ctrl   = aws_iam_role.lbc.arn
  }
}
