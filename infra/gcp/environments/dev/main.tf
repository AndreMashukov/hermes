terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # Dev uses local state on the writable /opt/data volume.
  # For shared environments, use the GCS backend template in backend.gcs.tf.example.
  backend "local" {
    path = "/opt/data/gcp/terraform-state/dev/terraform.tfstate"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

module "cloud_run_stack" {
  source = "../../modules/cloud-run-stack"

  project_id            = var.project_id
  region                  = var.region
  environment             = "dev"
  service_name            = var.service_name
  image                   = var.image
  repository_id           = var.repository_id
  ingress                 = var.ingress
  allow_unauthenticated   = var.allow_unauthenticated
  invoker_members         = var.invoker_members
  min_instance_count      = var.min_instance_count
  max_instance_count      = var.max_instance_count
  container_port          = var.container_port
  cpu_limit               = var.cpu_limit
  memory_limit            = var.memory_limit
  env_vars                = var.env_vars
  secret_env_vars         = var.secret_env_vars
  labels                  = var.labels
  deletion_protection     = var.deletion_protection
}
