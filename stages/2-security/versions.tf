terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    # Solo para google_project_service_identity (crear los service agents de
    # Cloud SQL y Secret Manager, que necesitan permiso sobre las llaves).
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 6.0"
    }
  }
}
