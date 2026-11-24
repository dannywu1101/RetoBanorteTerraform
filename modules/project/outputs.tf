output "project_id" {
  description = "ID del proyecto (bnt-<carpeta>-<función>-<nn>)."
  value       = google_project.this.project_id
}

output "project_number" {
  description = "Número del proyecto; lo piden VPC Service Controls y los service agents."
  value       = google_project.this.number
}

output "enabled_apis" {
  description = "APIs habilitadas en el proyecto."
  value       = sort([for s in google_project_service.this : s.service])
}
