# Ejemplo: bucket de datos de dev cifrado con su llave.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "data_dev" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  name       = "bnt-dev-app-data-123456789012"
  kms_key    = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gcs"

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "bucket" {
  description = "Nombre del bucket."
  value       = module.data_dev.name
}
