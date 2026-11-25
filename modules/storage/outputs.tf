output "name" {
  description = "Nombre del bucket."
  value       = google_storage_bucket.this.name
}

output "url" {
  description = "URL gs:// del bucket."
  value       = google_storage_bucket.this.url
}

output "retention_policy" {
  description = "Política de retención del bucket: lista vacía si no tiene; si tiene, un elemento con `retention_period` (segundos) e `is_locked`."
  value       = google_storage_bucket.this.retention_policy
}
