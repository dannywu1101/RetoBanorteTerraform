output "instance_name" {
  description = "Nombre de la instancia principal."
  value       = google_sql_database_instance.primary.name
}

output "connection_name" {
  description = "Nombre de conexión (<proyecto>:<región>:<instancia>) que usa el Cloud SQL Auth Proxy."
  value       = google_sql_database_instance.primary.connection_name
}

output "private_ip" {
  description = "IP privada de la instancia principal."
  value       = google_sql_database_instance.primary.private_ip_address
}

output "native_backups_enabled" {
  description = "true si la instancia principal usa respaldos nativos; false si los hace Backup and DR. Se lee del recurso, no de la variable."
  value       = google_sql_database_instance.primary.settings[0].backup_configuration[0].enabled
}

output "dr_replica_name" {
  description = "Nombre de la réplica de DR, o null si no hay."
  value       = one(google_sql_database_instance.dr_replica[*].name)
}
