# Ejemplo: respaldo diario de la instancia primaria de Cloud SQL de prod.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "backup_dr_prod" {
  source = "../.."

  project_id  = "bnt-sandbox-ejemplo"
  env         = "prod"
  region      = "us-central1"
  instance_id = "bnt-prod-app-sql"

  # TODO(equipo): hora UTC de la ventana diaria; aún no está decidida.
  backup_start_hour = 8

  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-seguridad-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "backup_vault_id" {
  description = "ID de la bóveda de respaldos."
  value       = module.backup_dr_prod.backup_vault_id
}
