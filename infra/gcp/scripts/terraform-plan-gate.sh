#!/usr/bin/env bash
# Run terraform plan and stop before apply. Intended as the review gate.
set -euo pipefail

ENVIRONMENT="${1:-dev}"
ENV_DIR="/shared/infra/gcp/environments/${ENVIRONMENT}"

if [[ ! -d "$ENV_DIR" ]]; then
  echo "Unknown environment directory: $ENV_DIR" >&2
  exit 1
fi

bash /shared/infra/gcp/scripts/gcp-init-workspace.sh

cd "$ENV_DIR"

if [[ ! -f terraform.tfvars ]]; then
  echo "Missing terraform.tfvars in $ENV_DIR" >&2
  echo "Copy terraform.tfvars.example and edit project/image values first." >&2
  exit 1
fi

terraform init -input=false
terraform fmt -check
terraform validate
terraform plan -input=false -out="/opt/data/gcp/terraform/${ENVIRONMENT}.tfplan"

echo
echo "Plan saved to /opt/data/gcp/terraform/${ENVIRONMENT}.tfplan"
echo "Ask the user for approval before running terraform apply."
