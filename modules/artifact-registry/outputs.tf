output "id" {
  description = "ID del repositorio."
  value       = google_artifact_registry_repository.this.id
}

output "name" {
  description = "Nombre del repositorio."
  value       = google_artifact_registry_repository.this.repository_id
}

output "url" {
  description = "Ruta para docker push/pull: <región>-docker.pkg.dev/<proyecto>/<repositorio>."
  value       = "${var.location}-docker.pkg.dev/${var.project_id}/${var.repository_id}"

  depends_on = [google_artifact_registry_repository.this]
}
