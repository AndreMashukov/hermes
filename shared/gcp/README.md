# Hermes GCP runtime config

Copy this file to the writable data volume inside the container:

```bash
mkdir -p /opt/data/gcp
cp /shared/gcp/environments.yaml /opt/data/gcp/environments.yaml
```

Edit project IDs, image URLs, invoker members, and GCS backend bucket names before provisioning.

The agent skill reads `/opt/data/gcp/environments.yaml` first, then falls back to `/shared/gcp/environments.yaml`.
