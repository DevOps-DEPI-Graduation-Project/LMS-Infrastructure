#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

TF="terraform/environments/dev"
RDS_ARN="$(terraform -chdir="$TF" output -raw rds_master_user_secret_arn)"

python3 - "$RDS_ARN" <<'PYTHON'
import sys
from pathlib import Path

path = Path("kubernetes/base/backend/externalsecret.yaml")
arn = sys.argv[1]
content = path.read_text()
placeholder = "RDS_SECRET_ARN_PLACEHOLDER"
if placeholder not in content:
    raise SystemExit(f"ERROR: {placeholder} not found in {path}")
path.write_text(content.replace(placeholder, arn))
print(f"Updated {path} with the RDS-managed secret ARN")
PYTHON

git --no-pager diff --stat
