# Ejemplo: permisos a un grupo y a una cuenta de servicio sobre una carpeta.
# Los IDs y correos son ficticios.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "iam_dev" {
  source = "../.."

  scope     = "folder"
  target_id = "folders/123456789012"

  bindings = {
    developers = {
      member = "group:gcp-desarrolladores@example.com"
      roles  = ["roles/container.developer", "roles/logging.viewer"]
    }
    deployer = {
      member = "serviceAccount:bnt-common-deploy@example.iam.gserviceaccount.com"
      roles  = ["roles/container.developer"]
    }
  }
}

output "bindings" {
  description = "Permisos concedidos."
  value       = module.iam_dev.bindings
}
