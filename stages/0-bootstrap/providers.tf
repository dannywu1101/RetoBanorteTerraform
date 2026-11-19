# 0-bootstrap lo aplica una persona una sola vez, con sus credenciales
# (gcloud auth application-default login). Después todo lo hace el pipeline.
provider "google" {
  project = var.project_id
  region  = var.region
}
