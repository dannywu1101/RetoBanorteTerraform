# Repositorio de imágenes de contenedor en Artifact Registry. De aquí bajan los
# clústeres GKE y aquí sube el pipeline de build las imágenes que firma
# (ADR 0012).

resource "google_artifact_registry_repository" "this" {
  project       = var.project_id
  location      = var.location
  repository_id = var.repository_id
  description   = "Imágenes construidas y firmadas por el pipeline (${var.repository_id})"
  format        = "DOCKER"
  kms_key_name  = var.kms_key
  labels        = var.labels

  # Una etiqueta publicada no se puede mover a otra imagen: lo que se firmó es
  # lo que se despliega.
  docker_config {
    immutable_tags = true
  }
}

resource "google_artifact_registry_repository_iam_member" "writer" {
  for_each = var.writers

  project    = var.project_id
  location   = google_artifact_registry_repository.this.location
  repository = google_artifact_registry_repository.this.name
  role       = "roles/artifactregistry.writer"
  member     = each.value
}

resource "google_artifact_registry_repository_iam_member" "reader" {
  for_each = var.readers

  project    = var.project_id
  location   = google_artifact_registry_repository.this.location
  repository = google_artifact_registry_repository.this.name
  role       = "roles/artifactregistry.reader"
  member     = each.value
}
