# ProtonVPN and GCP API reachability

Hermes starts ProtonVPN before the gateway (`start-protonvpn.sh`). Most outbound
traffic is routed through the VPN tunnel. GCP HTTPS APIs usually work, but some
VPN exit nodes or DNS setups can cause intermittent failures.

## Symptoms

- `gcloud auth print-access-token` hangs or fails
- `terraform plan` fails with connection timeouts to `*.googleapis.com`
- `curl https://oauth2.googleapis.com/` times out
- Dashboard on port 9119 still works (it has an iptables bypass)

## Diagnostic

```bash
bash /shared/infra/gcp/scripts/gcp-connectivity-check.sh
bash /shared/infra/gcp/scripts/gcp-auth-check.sh
```

## Likely causes

1. **ADC not mounted** — set `GOOGLE_APPLICATION_CREDENTIALS` or run ADC login on the host and mount the JSON into `/shared/gcp/`.
2. **Wrong project** — set `GOOGLE_CLOUD_PROJECT`, `GCLOUD_PROJECT`, or `CLOUDSDK_CORE_PROJECT`.
3. **VPN routing** — GCP API endpoints may be unreachable from the current VPN exit.
4. **`data/.env` override** — an empty value in `data/.env` can clobber Docker-injected GCP env vars.

## Safe troubleshooting order

1. Verify auth with `gcp-auth-check.sh`.
2. Verify HTTPS reachability with `gcp-connectivity-check.sh`.
3. Confirm project env vars are non-empty inside the container.
4. Retry from a host shell outside VPN only for diagnosis; do not disable VPN in production compose without an explicit user request.

## Do not

- Do not run `terraform apply` repeatedly while connectivity is failing.
- Do not paste service account JSON into chat or committed files.
- Do not disable `read_only` or approval gates to work around auth issues.
