# Ejemplo: clúster Autopilot privado de dev.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "gke_dev" {
  source = "../.."

  # Salida apply_service_account de 0-bootstrap.
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-ejemplo.iam.gserviceaccount.com"

  project_id        = "bnt-sandbox-ejemplo"
  env               = "dev"
  network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-net-spoke-vpc"
  subnet_self_link  = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
  secrets_kms_key   = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"

  deletion_protection = false

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "cluster" {
  description = "Nombre del clúster."
  value       = module.gke_dev.cluster_name
}
