variable "bucket_name" {
  description = "Existing LMS application S3 bucket name"
  type        = string
}

variable "backend_iam_user" {
  description = "Existing IAM user used by the LMS backend"
  type        = string
}

variable "backend_policy_name" {
  description = "Existing IAM policy name for backend S3 access"
  type        = string
}

