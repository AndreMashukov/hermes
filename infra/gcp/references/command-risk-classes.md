# Command risk classes for GCP / Terraform

Hermes uses `approvals.mode: manual` and a command allowlist. Treat commands by risk class.

## Auto-allowed (read-only)

These may run without asking when gathering context:

| Command | Purpose |
|---------|---------|
| `gcloud auth list` | Show active accounts |
| `gcloud config get-value project` | Show configured project |
| `gcloud services list --enabled` | Inspect enabled APIs |
| `gcloud run services describe` | Inspect Cloud Run service |
| `gcloud run services get-iam-policy` | Inspect invoker bindings |
| `gcloud artifacts repositories list` | Inspect Artifact Registry |
| `terraform fmt -check` | Format check |
| `terraform validate` | Config validation |
| `terraform plan` | Non-mutating plan |
| `bash /shared/infra/gcp/scripts/gcp-*-check.sh` | Read-only probes |

## Approval required (mutating)

Ask the user explicitly before running:

| Command | Risk |
|---------|------|
| `terraform apply` | Creates/updates/deletes infra per plan |
| `terraform destroy` | Destroys all managed resources in state |
| `gcloud run deploy` | Direct Cloud Run mutation bypassing Terraform state |
| `gcloud run services delete` | Deletes Cloud Run service |
| `gcloud run services add-iam-policy-binding` | Changes invoker access |
| `gcloud run services remove-iam-policy-binding` | Removes invoker access |
| `gcloud services enable` | Enables project APIs |
| `gcloud services disable` | Disables project APIs |
| `gcloud iam service-accounts *` | Service account lifecycle |
| `gcloud secrets *` | Secret Manager mutations |
| `gcloud projects delete` | Project deletion |

## Destructive (extra confirmation)

Require a clear typed confirmation in addition to normal approval:

| Command | Notes |
|---------|-------|
| `terraform destroy` | Show full plan summary first |
| `gcloud run services delete` | Confirm service name + project + region |
| `gcloud projects delete` | Never run unless user names exact project |
| Removing prod `deletion_protection` | Treat as destructive |

## Workflow rule

Never combine plan and apply in one tool call. Required sequence:

1. `terraform plan`
2. Summarize adds/changes/destroys
3. Ask for approval
4. Run exactly one mutating command

Same rule applies to direct `gcloud` mutations when Terraform is not the state owner.
