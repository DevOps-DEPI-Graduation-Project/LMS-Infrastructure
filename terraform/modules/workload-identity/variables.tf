variable "cluster_name" {
  description = "EKS cluster name (Pod Identity associations are created on it)"
  type        = string
}

variable "environment" {
  description = "Environment name, also used as the Secrets Manager prefix (lms/<environment>/...)"
  type        = string
}

variable "app_namespace" {
  description = "Namespace the LMS workloads run in"
  type        = string
  default     = "lms-dev"
}

variable "app_bucket_name" {
  description = "Existing S3 bucket used by the Django backend for media"
  type        = string
}

variable "rds_master_secret_arn" {
  description = "ARN of the RDS-managed master credentials secret"
  type        = string
}

variable "db_host" {
  description = "RDS hostname"
  type        = string
}

variable "db_port" {
  description = "RDS port"
  type        = number
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "db_user" {
  description = "Database username"
  type        = string
}
