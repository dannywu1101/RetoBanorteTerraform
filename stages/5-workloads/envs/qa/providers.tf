# Credenciales: Application Default Credentials en local y Workload Identity
# en el pipeline. Nunca llaves JSON.
provider "google" {
  project = local.project_id
  region  = local.region
}
