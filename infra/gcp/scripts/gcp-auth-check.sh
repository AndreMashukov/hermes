#!/usr/bin/env bash
# Read-only GCP auth and project sanity check.
set -euo pipefail

echo "== gcloud auth list =="
gcloud auth list 2>&1 || true

echo
echo "== active account =="
gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>&1 || true

echo
echo "== configured project =="
gcloud config get-value project 2>&1 || true

echo
echo "== ADC file =="
if [[ -n "${GOOGLE_APPLICATION_CREDENTIALS:-}" && -f "${GOOGLE_APPLICATION_CREDENTIALS}" ]]; then
  echo "GOOGLE_APPLICATION_CREDENTIALS=${GOOGLE_APPLICATION_CREDENTIALS} (present)"
else
  echo "GOOGLE_APPLICATION_CREDENTIALS not set or file missing"
  echo "Run on host: gcloud auth application-default login"
fi

echo
echo "== token probe (ADC, stdout discarded) =="
if gcloud auth application-default print-access-token >/dev/null 2>&1; then
  echo "Access token available (application-default)"
elif gcloud auth print-access-token >/dev/null 2>&1; then
  echo "Access token available (gcloud user credentials)"
else
  echo "No usable access token"
fi
