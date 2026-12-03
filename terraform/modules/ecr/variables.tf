variable "repositories" {
  description = "Map of ECR repositories to create"
  type = map(object({
    description = string
  }))
}
