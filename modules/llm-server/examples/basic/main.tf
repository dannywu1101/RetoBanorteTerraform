# Ejemplo: servidor LLM de dev en CPU, con el disco cifrado con su llave.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "llm_dev" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  env        = "dev"
  zone       = "us-central1-a"
  subnetwork = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
  kms_key    = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "endpoint" {
  description = "URL interna de la API del modelo."
  value       = module.llm_dev.endpoint
}
