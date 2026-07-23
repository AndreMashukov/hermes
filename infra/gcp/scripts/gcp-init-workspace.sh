#!/usr/bin/env bash
# Initialize writable GCP/Terraform paths on the Hermes data volume.
set -euo pipefail

mkdir -p \
  /opt/data/.config/gcloud \
  /opt/data/.terraform.d/plugin-cache \
  /opt/data/gcp/terraform-state/dev \
  /opt/data/gcp/terraform

if [[ ! -f /opt/data/.terraform.d/terraformrc ]]; then
  cat > /opt/data/.terraform.d/terraformrc <<'EOF'
plugin_cache_dir = "/opt/data/.terraform.d/plugin-cache"
EOF
fi

if [[ -f /shared/gcp/environments.yaml && ! -f /opt/data/gcp/environments.yaml ]]; then
  cp /shared/gcp/environments.yaml /opt/data/gcp/environments.yaml
  echo "Copied /shared/gcp/environments.yaml -> /opt/data/gcp/environments.yaml"
fi

echo "GCP workspace ready:"
echo "  CLOUDSDK_CONFIG=${CLOUDSDK_CONFIG:-/opt/data/.config/gcloud}"
echo "  TF_PLUGIN_CACHE_DIR=${TF_PLUGIN_CACHE_DIR:-/opt/data/.terraform.d/plugin-cache}"
echo "  config=${CONFIG_PATH:-/opt/data/gcp/environments.yaml}"
