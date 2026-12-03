variable "github_org" {
  description = "GitHub organization containing the LMS repositories"
  type        = string
}

variable "repository_arns" {
  description = "ECR repository ARNs keyed by repository name"
  type        = map(string)
}
