# Ejemplo: MIG regional privado de prod con Shielded VM y disco con CMEK.
# No se aplica en el sandbox.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "mig" {
  source = "../.."

  project_id   = "bnt-sandbox-example"
  name         = "bnt-prod-app-mig"
  region       = "us-central1"
  subnetwork   = "projects/bnt-sandbox-example/regions/us-central1/subnetworks/bnt-prod-app-snet"
  source_image = "projects/bnt-sandbox-example/global/images/bnt-app-v1"
  kms_key      = "projects/bnt-sandbox-example/locations/us-central1/keyRings/bnt-prod-keyring/cryptoKeys/gke"
  labels = {
    env         = "prod"
    app         = "mig"
    owner       = "gcp-desarrolladores"
    cost_center = "tec-reto"
    managed_by  = "terraform"
  }
}
