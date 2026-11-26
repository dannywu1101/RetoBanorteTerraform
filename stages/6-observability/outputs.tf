output "logs_bucket" {
  description = "Bucket con los logs centralizados (CMEK, retención limitada)."
  value       = module.logs_bucket.name
}

output "alert_policies" {
  description = "Nombres de las políticas de alerta."
  value       = [for p in google_monitoring_alert_policy.this : p.display_name]
}

output "budget_name" {
  description = "Nombre del presupuesto (billingAccounts/.../budgets/...). null con budget_enabled = false. Sensible: incluye el ID de la cuenta de facturación."
  value       = one(google_billing_budget.this[*].name)
  sensitive   = true
}

output "audit_log_metrics" {
  description = "Métricas de logs de auditoría (CIS 2.4 a 2.11); cada una tiene una alerta con el mismo nombre."
  value       = [for m in google_logging_metric.audit : m.name]
}
