# Ejemplo: servidor LLM de dev en CPU, con el disco cifrado con su llave y
# nginx con token delante de Ollama.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

module "llm_dev" {
  source = "../.."

  # Salida apply_service_account de 0-bootstrap.
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-ejemplo.iam.gserviceaccount.com"

  project_id = "bnt-sandbox-ejemplo"
  env        = "dev"
  zone       = "us-central1-a"
  subnetwork = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
  kms_key    = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"

  # Token en Secret Manager (llave secrets) y firewall solo desde los pods.
  token_kms_key   = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
  token_readers   = { app = "serviceAccount:bnt-dev-app@bnt-sandbox-ejemplo.iam.gserviceaccount.com" }
  firewall_policy = "bnt-dev-net-fw-policy"
  client_cidrs    = ["10.10.64.0/18"]

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "endpoint" {
  description = "URL interna de la API del modelo."
  value       = module.llm_dev.endpoint
}

output "token_secret_id" {
  description = "Secreto con el token de acceso (no el valor)."
  value       = module.llm_dev.token_secret_id
}
