data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    3
  )
}

module "vpc" {
  source = "../../modules/vpc"

  name               = "lms-dev"
  vpc_cidr           = "10.20.0.0/16"
  availability_zones = local.availability_zones

  public_subnet_cidrs = [
    "10.20.1.0/24",
    "10.20.2.0/24",
    "10.20.3.0/24"
  ]

  private_subnet_cidrs = [
    "10.20.11.0/24",
    "10.20.12.0/24",
    "10.20.13.0/24"
  ]

  tags = {
    Project     = "DEPI-LMS"
    Environment = "dev"
  }
}


module "ecr" {
  source = "../../modules/ecr"

  repositories = {
    lms-backend = {
      description = "LMS Django Backend"
    }

    lms-student-web = {
      description = "LMS Angular Student Web"
    }

    lms-admin-web = {
      description = "LMS Flutter Admin and Instructor Web"
    }
  }
}
module "iam" {
  source = "../../modules/iam"

  github_org = "DevOps-DEPI-Graduation-Project"

  repository_arns = module.ecr.repository_arns
}



module "eks" {
  source = "../../modules/eks"

  cluster_name    = "lms-dev-eks"
  cluster_version = "1.37"
  environment     = "dev"

  cluster_role_arn               = module.iam.eks_cluster_role_arn
  node_role_arn                  = module.iam.eks_node_role_arn
  vpc_cni_role_arn               = module.iam.eks_vpc_cni_role_arn
  github_role_arns               = module.iam.github_role_arns
  github_infrastructure_role_arn = module.iam.github_infrastructure_role_arn
  admin_principal_arn            = "arn:aws:iam::110844250998:user/taha"

  private_subnet_ids = module.vpc.private_subnet_ids

  cluster_endpoint_public_access_cidrs = [
    "156.207.38.225/32"
  ]

  node_instance_types = ["t3.medium"]

  node_min_size     = 2
  node_desired_size = 2
  node_max_size     = 3
  depends_on = [
    module.iam
  ]
}

module "rds" {
  source = "../../modules/rds"

  name       = "lms-dev"
  identifier = "lms-dev-mysql"

  vpc_id                        = module.vpc.vpc_id
  private_subnet_ids            = module.vpc.private_subnet_ids
  eks_cluster_security_group_id = module.eks.cluster_security_group_id

  database_name   = "lms"
  master_username = "lms_admin"

  engine_version = "8.4.11"
  instance_class = "db.t3.micro"

  allocated_storage     = 20
  max_allocated_storage = 0

  backup_retention_period = 1
}

module "workload_identity" {
  source = "../../modules/workload-identity"

  cluster_name = module.eks.cluster_name
  environment  = "dev"

  app_namespace   = "lms-dev"
  app_bucket_name = "commit-ma3ana-lms-storage-2026-v3"

  rds_master_secret_arn = module.rds.master_user_secret_arn
  db_host               = module.rds.db_instance_address
  db_port               = module.rds.db_instance_port
  db_name               = module.rds.database_name
  db_user               = module.rds.master_username
}
