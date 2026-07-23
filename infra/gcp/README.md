# Hermes GCP Terraform

Terraform-first provisioning for a Cloud Run stack:

- Artifact Registry repository
- Dedicated Cloud Run runtime service account
- Secret Manager secrets and scoped IAM
- Cloud Run v2 service
- Cloud Run invoker IAM bindings

## Layout

```text
infra/gcp/
  modules/cloud-run-stack/     # reusable module
  environments/dev/            # local backend (sandbox)
  environments/staging/        # GCS backend
  environments/prod/           # GCS backend
shared/gcp/environments.yaml   # Hermes agent YAML config
```

Inside the container, mount `./infra` at `/shared/infra` and keep Terraform
working state under `/opt/data/gcp/`.

## Prerequisites

1. Rebuild the Hermes image so `gcloud` and `terraform` are available.
2. Authenticate with user ADC on the host, then mount credentials into the container:

   ```bash
   gcloud auth application-default login
   ```

   Or mount a service account JSON at `/shared/gcp/credentials.json` and set
   `GOOGLE_APPLICATION_CREDENTIALS=/shared/gcp/credentials.json`.

3. Copy `shared/gcp/environments.yaml` to `/opt/data/gcp/environments.yaml`
   and fill in project IDs, image URLs, and backend bucket names.

## Dev workflow

```bash
cd /shared/infra/gcp/environments/dev
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform fmt -check
terraform validate
terraform plan -out=tfplan
# ask user for approval
terraform apply tfplan
```

## Staging / prod workflow

1. Create a GCS bucket for remote state.
2. Edit the `backend "gcs"` block in the environment `main.tf`.
3. Run the same saved-plan flow (`terraform plan -out=tfplan` → approval → `terraform apply tfplan`).

## gcloud support commands

Use `gcloud` for read-only inspection and image workflows. Prefer Terraform for
create/update/delete so `terraform plan` remains the review surface.

Examples:

```bash
gcloud auth list
gcloud config get-value project
gcloud run services describe hermes-app-dev --region asia-southeast1
gcloud artifacts repositories list --location asia-southeast1
```

## Safety

- Low-risk reads may run automatically.
- `terraform apply`, `terraform destroy`, IAM mutations, API enable/disable, and
  `gcloud run services delete` require explicit user approval in Hermes.
- See `data/skills/devops/gcp-terraform-cloud-run/SKILL.md` for the agent workflow.

## VPN note

Hermes routes outbound traffic through ProtonVPN. If GCP API calls fail, run:

```bash
bash /shared/infra/gcp/scripts/gcp-connectivity-check.sh
```

See the skill for troubleshooting steps.
