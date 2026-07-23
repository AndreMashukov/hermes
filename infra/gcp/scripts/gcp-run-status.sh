#!/usr/bin/env bash
# Read-only Cloud Run service inspection.
set -euo pipefail

ENVIRONMENT="${1:-dev}"
CONFIG="${CONFIG_PATH:-/opt/data/gcp/environments.yaml}"

extract_yaml_value() {
  local key="$1"
  awk -v env="$ENVIRONMENT" -v key="$key" '
    $0 ~ "^  " env ":" { in_env=1; next }
    in_env && $0 ~ /^  [a-zA-Z0-9_-]+:/ { exit }
    in_env && $0 ~ "^    " key ":" {
      val=$2
      gsub(/"/, "", val)
      print val
      exit
    }
  ' "$CONFIG"
}

if [[ ! -f "$CONFIG" ]]; then
  echo "Missing config: $CONFIG" >&2
  exit 1
fi

PROJECT_ID="$(extract_yaml_value project_id)"
REGION="$(extract_yaml_value region)"
SERVICE="$(extract_yaml_value service_name)"

if [[ -z "$PROJECT_ID" || -z "$REGION" || -z "$SERVICE" ]]; then
  echo "Could not parse environment '$ENVIRONMENT' from $CONFIG" >&2
  exit 1
fi

echo "Environment: $ENVIRONMENT"
echo "Project:     $PROJECT_ID"
echo "Region:      $REGION"
echo "Service:     $SERVICE"
echo

gcloud run services describe "$SERVICE" \
  --project="$PROJECT_ID" \
  --region="$REGION" \
  --format='yaml(status.url,status.latestReadyRevisionName,status.conditions,spec.template.spec.serviceAccountName)'

echo
echo "== IAM invoker bindings =="
gcloud run services get-iam-policy "$SERVICE" \
  --project="$PROJECT_ID" \
  --region="$REGION" \
  --format='yaml(bindings)'
