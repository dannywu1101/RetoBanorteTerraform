# Ejemplo: el clúster de prod jala el paquete aprobado, fijado por digest.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "config_sync" {
  source = "../.."

  project_id             = "bnt-sandbox-ejemplo"
  env                    = "prod"
  cluster_id             = "projects/bnt-sandbox-ejemplo/locations/us-central1/clusters/bnt-prod-app-gke"
  workload_identity_pool = "bnt-sandbox-ejemplo.svc.id.goog"
  package                = "us-central1-docker.pkg.dev/bnt-sandbox-ejemplo/bnt-common-config/prod"
  package_digest         = "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  repository_name        = "bnt-common-config"

  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "synced_package" {
  description = "Paquete sincronizado."
  value       = module.config_sync.synced_package
}
