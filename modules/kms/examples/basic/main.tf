# Ejemplo: keyring de dev con una llave para Cloud SQL y otra para Storage.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "kms_dev" {
  source = "../.."

  project_id   = "bnt-sandbox-ejemplo"
  keyring_name = "bnt-dev-sec-usc1-kr"
  location     = "us-central1"

  keys = {
    sql = { cloud_sql = "serviceAccount:service-123456789012@gcp-sa-cloud-sql.iam.gserviceaccount.com" }
    gcs = { storage = "serviceAccount:service-123456789012@gs-project-accounts.iam.gserviceaccount.com" }
  }

  labels = {
    env         = "dev"
    app         = "security"
    owner       = "gcp-seguridad-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "key_ids" {
  description = "IDs de las llaves."
  value       = module.kms_dev.key_ids
}
