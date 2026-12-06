
locals {
  github_repositories = {
    backend = {
      repository = "LMS_backend"
      ecr_name   = "lms-backend"
    }

    student_web = {
      repository = "LMS-Student-Web"
      ecr_name   = "lms-student-web"
    }

    admin_web = {
      repository = "LMS-Admin-Instructor"
      ecr_name   = "lms-admin-web"
    }
  }

  ecr_push_actions = [
    "ecr:BatchCheckLayerAvailability",
    "ecr:CompleteLayerUpload",
    "ecr:InitiateLayerUpload",
    "ecr:PutImage",
    "ecr:UploadLayerPart"
  ]
}

# GitHub Actions OIDC Provider
resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com"
  ]

  tags = {
    Name = "lms-github-actions-oidc"
  }
}

# GitHub Actions Roles
resource "aws_iam_role" "github_actions" {
  for_each = local.github_repositories

  name = "lms-github-${each.key}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Federated = aws_iam_openid_connect_provider.github.arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_org}/${each.value.repository}:ref:refs/heads/main"
          }
        }
      }
    ]
  })

  tags = {
    Name       = "lms-github-${each.key}"
    Component  = "CI"
    Repository = each.value.repository
  }
}

# ECR Push Permissions
resource "aws_iam_role_policy" "github_ecr_push" {
  for_each = local.github_repositories

  name = "lms-ecr-push-${each.key}"
  role = aws_iam_role.github_actions[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ECRAuthorization"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid      = "PushToOwnRepository"
        Effect   = "Allow"
        Action   = local.ecr_push_actions
        Resource = var.repository_arns[each.value.ecr_name]
      }
    ]
  })
}

# EKS Cluster Role
resource "aws_iam_role" "eks_cluster" {
  name = "lms-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "eks.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name      = "lms-eks-cluster-role"
    Component = "EKS"
  }
}

resource "aws_iam_role_policy_attachment" "eks_cluster" {
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# EKS Worker Node Role
resource "aws_iam_role" "eks_node" {
  name = "lms-eks-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "ec2.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name      = "lms-eks-node-role"
    Component = "EKS"
  }
}

resource "aws_iam_role_policy_attachment" "eks_node_worker" {
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "eks_node_ecr" {
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
}

# EKS VPC CNI Pod Identity Role
resource "aws_iam_role" "eks_vpc_cni" {
  name = "lms-eks-vpc-cni-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "pods.eks.amazonaws.com"
        }

        Action = [
          "sts:AssumeRole",
          "sts:TagSession"
        ]
      }
    ]
  })

  tags = {
    Name      = "lms-eks-vpc-cni-role"
    Component = "EKS-Addon"
  }
}

resource "aws_iam_role_policy_attachment" "eks_vpc_cni" {
  role       = aws_iam_role.eks_vpc_cni.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

# Argo CD Image Updater Pod Identity Role
resource "aws_iam_role" "argocd_image_updater" {
  name = "lms-argocd-image-updater-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "pods.eks.amazonaws.com"
        }

        Action = [
          "sts:AssumeRole",
          "sts:TagSession"
        ]
      }
    ]
  })

  tags = {
    Name      = "lms-argocd-image-updater-role"
    Component = "ArgoCD-Image-Updater"
  }
}

# ECR Read-Only Permissions
resource "aws_iam_role_policy" "argocd_image_updater_ecr_read" {
  name = "lms-argocd-image-updater-ecr-read"
  role = aws_iam_role.argocd_image_updater.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ECRAuthorization"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ReadLMSImages"
        Effect = "Allow"

        Action = [
          "ecr:BatchGetImage",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]

        Resource = [
          var.repository_arns["lms-backend"],
          var.repository_arns["lms-student-web"],
          var.repository_arns["lms-admin-web"]
        ]
      }
    ]
  })
}



resource "aws_iam_role_policy" "github_eks_describe" {
  for_each = local.github_repositories

  name = "lms-eks-describe-${each.key}"
  role = aws_iam_role.github_actions[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["eks:DescribeCluster"]
      Resource = "arn:aws:eks:eu-north-1:110844250998:cluster/lms-dev-eks"
    }]
  })
}
