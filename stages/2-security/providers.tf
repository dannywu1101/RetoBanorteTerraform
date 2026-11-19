# Credenciales: Application Default Credentials en local y Workload Identity
# en el pipeline. Nunca llaves JSON.
provider "google" {
  project = var.project_id
}

provider "google-beta" {
  project = var.project_id
}
