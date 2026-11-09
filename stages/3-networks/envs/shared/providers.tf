# Autenticación por Application Default Credentials (gcloud auth application-default login)
# en local y por Workload Identity Federation en el pipeline. Nunca con llaves JSON.
provider "google" {
  project = var.hub_project_id
  region  = "us-central1"
}
