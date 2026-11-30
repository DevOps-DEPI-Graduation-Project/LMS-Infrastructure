terraform {
  backend "s3" {
    bucket       = "commit-ma3ana-lms-tfstate-v1"
    key          = "dev/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
