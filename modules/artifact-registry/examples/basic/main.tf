# Ejemplo: repositorio común de imágenes donde solo el pipeline de build sube.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "images" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  kms_key    = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/ar"

  writers = {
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

output "url" {
  description = "Ruta del repositorio."
  value       = module.images.url
}
