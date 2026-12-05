data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  secret_prefix = "lms/${var.environment}"

  pod_identity_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

############################
# Application secrets
############################

resource "random_password" "django_secret_key" {
  length  = 64
  special = false
}

# Non-human values the backend needs. Managed by Terraform.
resource "aws_secretsmanager_secret" "backend_infra" {
  name                    = "${local.secret_prefix}/backend-infra"
  description             = "Django SECRET_KEY and RDS connection details"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "backend_infra" {
  secret_id = aws_secretsmanager_secret.backend_infra.id

  secret_string = jsonencode({
    secret_key = random_password.django_secret_key.result
    DB_HOST    = var.db_host
    DB_PORT    = tostring(var.db_port)
    DB_NAME    = var.db_name
    DB_USER    = var.db_user
  })
}

# SMTP settings. Created with placeholders; edit the values in the console
# (Terraform will not overwrite them afterwards).
resource "aws_secretsmanager_secret" "backend_email" {
  name                    = "${local.secret_prefix}/backend-email"
  description             = "SMTP settings for the Django backend"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "backend_email" {
  secret_id = aws_secretsmanager_secret.backend_email.id

  secret_string = jsonencode({
    EMAIL_HOST          = "smtp.example.com"
    EMAIL_PORT          = "587"
    EMAIL_HOST_USER     = "change-me"
    EMAIL_HOST_PASSWORD = "change-me"
    DEFAULT_FROM_EMAIL  = "no-reply@example.com"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# GitHub token used by Argo CD Image Updater to commit new image tags.
# Terraform creates only the empty secret. Store {"username":"...","password":"<PAT>"}.
resource "aws_secretsmanager_secret" "gitops_git_creds" {
  name                    = "${local.secret_prefix}/gitops-git-creds"
  description             = "GitHub username + PAT with write access to the GitOps repo"
  recovery_window_in_days = 0
}

############################
# Backend -> S3 (Pod Identity)
############################

resource "aws_iam_role" "backend" {
  name               = "lms-${var.environment}-backend-pod"
  assume_role_policy = local.pod_identity_trust

  tags = { Component = "Backend" }
}

resource "aws_iam_role_policy" "backend_s3" {
  name = "lms-${var.environment}-backend-s3"
  role = aws_iam_role.backend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = "arn:aws:s3:::${var.app_bucket_name}"
      },
      {
        Sid      = "ManageObjects"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
        Resource = "arn:aws:s3:::${var.app_bucket_name}/*"
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "backend" {
  cluster_name    = var.cluster_name
  namespace       = var.app_namespace
  service_account = "backend"
  role_arn        = aws_iam_role.backend.arn
}

############################
# External Secrets Operator -> Secrets Manager
############################

resource "aws_iam_role" "external_secrets" {
  name               = "lms-${var.environment}-external-secrets"
  assume_role_policy = local.pod_identity_trust

  tags = { Component = "ExternalSecrets" }
}

resource "aws_iam_role_policy" "external_secrets" {
  name = "lms-${var.environment}-read-secrets"
  role = aws_iam_role.external_secrets.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "ReadLMSSecrets"
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ]
      Resource = [
        var.rds_master_secret_arn,
        aws_secretsmanager_secret.backend_infra.arn,
        aws_secretsmanager_secret.backend_email.arn,
        aws_secretsmanager_secret.gitops_git_creds.arn
      ]
    }]
  })
}

resource "aws_eks_pod_identity_association" "external_secrets" {
  cluster_name    = var.cluster_name
  namespace       = "external-secrets"
  service_account = "external-secrets"
  role_arn        = aws_iam_role.external_secrets.arn
}

############################
# ECR token refresher for Argo CD Image Updater
############################

resource "aws_iam_role" "ecr_credentials_sync" {
  name               = "lms-${var.environment}-ecr-credentials-sync"
  assume_role_policy = local.pod_identity_trust

  tags = { Component = "ArgoCD-Image-Updater" }
}

resource "aws_iam_role_policy" "ecr_credentials_sync" {
  name = "lms-${var.environment}-ecr-get-token"
  role = aws_iam_role.ecr_credentials_sync.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ecr:GetAuthorizationToken"]
      Resource = "*"
    }]
  })
}

resource "aws_eks_pod_identity_association" "ecr_credentials_sync" {
  cluster_name    = var.cluster_name
  namespace       = "argocd"
  service_account = "ecr-credentials-sync"
  role_arn        = aws_iam_role.ecr_credentials_sync.arn
}

############################
# AWS Load Balancer Controller (Ingress -> ALB)
############################

resource "aws_iam_policy" "lbc" {
  name   = "lms-${var.environment}-aws-load-balancer-controller"
  policy = file("${path.module}/lbc_iam_policy.json")
}

resource "aws_iam_role" "lbc" {
  name               = "lms-${var.environment}-aws-load-balancer-controller"
  assume_role_policy = local.pod_identity_trust

  tags = { Component = "Ingress" }
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = var.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lbc.arn
}
