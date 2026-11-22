output "logs_bucket" {
  description = "Bucket con los logs centralizados (CMEK, retención limitada)."
  value       = module.logs_bucket.name
}

output "alert_policies" {
  description = "Nombres de las políticas de alerta."
  value       = [for p in google_monitoring_alert_policy.this : p.display_name]
}
