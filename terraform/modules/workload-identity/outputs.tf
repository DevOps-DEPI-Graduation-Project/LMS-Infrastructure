output "backend_secret_names" {
  description = "Secrets Manager secrets consumed by the backend"
  value = {
    infra = aws_secretsmanager_secret.backend_infra.name
    email = aws_secretsmanager_secret.backend_email.name
  }
}

output "pod_identity_role_arns" {
  value = {
    backend              = aws_iam_role.backend.arn
    external_secrets     = aws_iam_role.external_secrets.arn
    load_balancer_ctrl   = aws_iam_role.lbc.arn
  }
}
