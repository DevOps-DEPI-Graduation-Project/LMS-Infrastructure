#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

TF="terraform/environments/dev"
RDS_ARN="$(terraform -chdir="$TF" output -raw rds_master_user_secret_arn)"
VPC_ID="$(terraform -chdir="$TF" output -raw vpc_id)"

export RDS_ARN VPC_ID

python3 - <<'PYTHON'
import os
import re
from pathlib import Path

replacements = [
    (
        Path("kubernetes/base/backend/externalsecret.yaml"),
        re.compile(r"RDS_SECRET_ARN_PLACEHOLDER|arn:aws:secretsmanager:[^,}\s]+"),
        os.environ["RDS_ARN"],
    ),
    (
        Path("argocd/apps/platform-aws-load-balancer-controller.yaml"),
        re.compile(r"VPC_ID_PLACEHOLDER|vpc-[0-9a-f]{8,17}"),
        os.environ["VPC_ID"],
    ),
]

pending = []
for path, pattern, value in replacements:
    content = path.read_text()
    updated, count = pattern.subn(lambda _: value, content)
    if count != 1:
        raise SystemExit(f"ERROR: {path}: expected 1 match, found {count}")
    pending.append((path, updated))

for path, updated in pending:
    path.write_text(updated)
    print(f"Updated {path}")
PYTHON

echo "RDS secret ARN: $RDS_ARN"
echo "VPC ID:         $VPC_ID"
git --no-pager diff --stat
