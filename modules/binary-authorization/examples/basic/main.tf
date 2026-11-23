# Ejemplo: política que bloquea las imágenes sin firma en todos los clústeres,
# salvo el de dev, que solo las registra en auditoría.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "binary_authorization" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  keyring_id = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-common-sec-usc1-kr"

  cluster_rules = {
    "us-central1.bnt-dev-app-gke" = "DRYRUN"
  }

  signers = {
    build = "serviceAccount:bnt-common-build@bnt-sandbox-ejemplo.iam.gserviceaccount.com"
  }

  labels = {
    env         = "common"
    app         = "security"
    owner       = "gcp-seguridad-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "attestor_id" {
  description = "ID del attestor."
  value       = module.binary_authorization.attestor_id
}
