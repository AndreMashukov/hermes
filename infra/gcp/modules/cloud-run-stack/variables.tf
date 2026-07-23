variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region for Cloud Run and Artifact Registry"
  type        = string
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
}

variable "service_name" {
  description = "Cloud Run service name"
  type        = string
}

variable "image" {
  description = "Container image URL (Artifact Registry or other)"
  type        = string
}

variable "repository_id" {
  description = "Artifact Registry repository ID"
  type        = string
  default     = "hermes-apps"
}

variable "ingress" {
  description = "Cloud Run ingress setting"
  type        = string
  default     = "INGRESS_TRAFFIC_ALL"
}

variable "allow_unauthenticated" {
  description = "Grant allUsers run.invoker on the Cloud Run service"
  type        = bool
  default     = false
}

variable "invoker_members" {
  description = "Additional IAM members granted roles/run.invoker"
  type        = list(string)
  default     = []
}

variable "min_instance_count" {
  description = "Minimum Cloud Run instances"
  type        = number
  default     = 0
}

variable "max_instance_count" {
  description = "Maximum Cloud Run instances"
  type        = number
  default     = 10
}

variable "container_port" {
  description = "Container port"
  type        = number
  default     = 8080
}

variable "cpu_limit" {
  description = "CPU limit for the Cloud Run container"
  type        = string
  default     = "1"
}

variable "memory_limit" {
  description = "Memory limit for the Cloud Run container"
  type        = string
  default     = "512Mi"
}

variable "env_vars" {
  description = "Plain environment variables for the Cloud Run container"
  type        = map(string)
  default     = {}
}

variable "secret_env_vars" {
  description = "Secret Manager secret IDs mapped to environment variable names"
  type        = map(string)
  default     = {}
}

variable "labels" {
  description = "Labels applied to managed resources"
  type        = map(string)
  default     = {}
}

variable "deletion_protection" {
  description = "Prevent accidental Cloud Run service deletion"
  type        = bool
  default     = true
}
