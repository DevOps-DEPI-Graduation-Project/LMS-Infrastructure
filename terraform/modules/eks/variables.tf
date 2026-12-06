
variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.37"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "cluster_role_arn" {
  description = "IAM role ARN for EKS control plane"
  type        = string
}

variable "node_role_arn" {
  description = "IAM role ARN for EKS worker nodes"
  type        = string
}

variable "vpc_cni_role_arn" {
  description = "IAM role ARN for VPC CNI Pod Identity"
  type        = string
}

variable "admin_principal_arn" {
  description = "IAM principal allowed to administer the cluster"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for EKS"
  type        = list(string)
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Allowed CIDRs for public Kubernetes API access"
  type        = list(string)

  validation {
    condition = alltrue([
      for cidr in var.cluster_endpoint_public_access_cidrs :
      can(cidrhost(cidr, 0))
    ])
    error_message = "All public endpoint access entries must be valid CIDR blocks."
  }
}

variable "node_instance_types" {
  description = "EC2 instance types for EKS worker nodes"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}
variable "github_role_arns" {
  description = "GitHub Actions IAM role ARNs authorized to deploy"
  type        = map(string)
}

variable "github_infrastructure_role_arn" {
  description = "GitHub Actions role allowed to bootstrap cluster-wide platform components"
  type        = string
}
