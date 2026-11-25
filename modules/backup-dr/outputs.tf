output "backup_vault_id" {
  description = "ID completo de la bóveda (projects/<proyecto>/locations/<región>/backupVaults/<nombre>)."
  value       = google_backup_dr_backup_vault.this.id
}

output "backup_vault_service_account" {
  description = "Cuenta de servicio de la bóveda. Si la instancia estuviera en OTRO proyecto, hay que darle roles/backupdr.cloudSqlOperator en ese proyecto; en el mismo proyecto no hace falta."
  value       = google_backup_dr_backup_vault.this.service_account
}

output "backup_plan_name" {
  description = "Nombre completo del plan de respaldo."
  value       = google_backup_dr_backup_plan.this.name
}

output "backup_plan_association_name" {
  description = "Nombre completo de la asociación entre el plan y la instancia."
  value       = google_backup_dr_backup_plan_association.this.name
}
