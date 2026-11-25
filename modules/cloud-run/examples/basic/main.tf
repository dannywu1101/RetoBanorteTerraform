# Ejemplo: servicio interno de dev, sin invocadores todavía.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "demo_dev" {
  source = "../.."

  # Salida apply_service_account de 0-bootstrap.
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-ejemplo.iam.gserviceaccount.com"

  project_id = "bnt-sandbox-ejemplo"
  env        = "dev"
  name       = "demo"
  image      = "us-central1-docker.pkg.dev/bnt-sandbox-ejemplo/bnt-common-images/demo@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  kms_key    = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/run"
  network_id = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-vpc"
  subnet_id  = "projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-usc1"

  # Solo cuentas de servicio o grupos; vacío = nadie puede llamarlo.
  invoker_members = []

  deletion_protection = false

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "uri" {
  description = "URL interna del servicio."
  value       = module.demo_dev.uri
}
