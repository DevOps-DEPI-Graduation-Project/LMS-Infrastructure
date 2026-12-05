#!/usr/bin/env bash
# After `terraform apply`, copy the two values Terraform knows but Git doesn't into the manifests:
#   - RDS managed-secret ARN  -> kubernetes/base/backend/externalsecret.yaml
#   - VPC ID                  -> argocd/apps/platform-aws-load-balancer-controller.yaml
# Then commit and push; Argo CD picks it up.
set -euo pipefail
cd "$(dirname "$0")/.."
TF=terraform/environments/dev
RDS_ARN=$(terraform -chdir=$TF output -raw rds_master_user_secret_arn)
VPC_ID=$(terraform -chdir=$TF output -raw vpc_id)
sed -i "s|RDS_SECRET_ARN_PLACEHOLDER\|arn:aws:secretsmanager:[^,} ]*|$RDS_ARN|" kubernetes/base/backend/externalsecret.yaml
sed -i "s|VPC_ID_PLACEHOLDER\|vpc-[0-9a-f]\{8,17\}|$VPC_ID|" argocd/apps/platform-aws-load-balancer-controller.yaml
echo "RDS secret ARN: $RDS_ARN"
echo "VPC ID:         $VPC_ID"
git --no-pager diff --stat
