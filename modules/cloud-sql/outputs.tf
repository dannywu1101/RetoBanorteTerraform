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

output "dr_replica_name" {
  description = "Nombre de la réplica de DR, o null si no hay."
  value       = one(google_sql_database_instance.dr_replica[*].name)
}
