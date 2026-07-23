#!/usr/bin/env bash
# Probe GCP API reachability from inside the Hermes container (VPN-aware).
set -euo pipefail

PROJECT="${GOOGLE_CLOUD_PROJECT:-${GCLOUD_PROJECT:-${CLOUDSDK_CORE_PROJECT:-}}}"

echo "== network route (default) =="
ip route show default 2>/dev/null || true

echo
echo "== DNS resolve run.googleapis.com =="
getent hosts run.googleapis.com 2>/dev/null || nslookup run.googleapis.com 2>/dev/null || true

echo
echo "== HTTPS probe: oauth2.googleapis.com =="
curl -fsS --max-time 15 -o /dev/null -w 'HTTP %{http_code} in %{time_total}s\n' \
  https://oauth2.googleapis.com/ || echo "oauth2.googleapis.com probe failed"

echo
echo "== HTTPS probe: cloudresourcemanager.googleapis.com =="
curl -fsS --max-time 15 -o /dev/null -w 'HTTP %{http_code} in %{time_total}s\n' \
  https://cloudresourcemanager.googleapis.com/ || echo "cloudresourcemanager probe failed"

echo
echo "== gcloud auth print-access-token =="
if gcloud auth print-access-token >/dev/null 2>&1; then
  echo "gcloud auth OK"
else
  echo "gcloud auth failed (credentials or VPN routing issue)"
fi

if [[ -n "$PROJECT" ]]; then
  echo
  echo "== gcloud services list (read-only, first 5) =="
  gcloud services list --project="$PROJECT" --enabled --limit=5 2>&1 || true
else
  echo
  echo "Set GOOGLE_CLOUD_PROJECT to test project-scoped API calls."
fi

echo
echo "If HTTPS probes fail but the dashboard works, ProtonVPN may be blocking GCP APIs."
echo "See data/skills/devops/gcp-terraform-cloud-run/references/vpn-troubleshooting.md"
