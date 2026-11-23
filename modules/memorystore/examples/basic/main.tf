# Ejemplo: Redis de dev, barato (1 GB, sin HA), con llave propia.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "redis_dev" {
  source = "../.."

  project_id     = "bnt-sandbox-ejemplo"
  env            = "dev"
  network_id     = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-net-spoke-vpc"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/redis"

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "redis_name" {
  description = "Nombre de la instancia de Redis."
  value       = module.redis_dev.name
}
