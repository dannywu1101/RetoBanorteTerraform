# Ejemplo: instancia de prod con alta disponibilidad y réplica en us-east4.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "sql_prod" {
  source = "../.."

  project_id     = "bnt-sandbox-ejemplo"
  env            = "prod"
  network_id     = "projects/bnt-sandbox-ejemplo/global/networks/bnt-prod-net-spoke-vpc"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/sql"

  tier              = "db-custom-2-7680"
  high_availability = true

  dr_replica = {
    region  = "us-east4"
    kms_key = "projects/bnt-sandbox-ejemplo/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/sql"
  }

  iam_service_accounts = { app = "bnt-prod-app@bnt-sandbox-ejemplo.iam.gserviceaccount.com" }

  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "connection_name" {
  description = "Nombre de conexión de la instancia."
  value       = module.sql_prod.connection_name
}
