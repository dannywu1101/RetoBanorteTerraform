# No hay salida auth_string: la contraseña no debe circular por las salidas
# (aunque quede en el estado; ADR 0017).

output "id" {
  description = "ID completo de la instancia de Redis."
  value       = google_redis_instance.this.id
}

output "name" {
  description = "Nombre de la instancia (bnt-<entorno>-app-redis[-sufijo])."
  value       = google_redis_instance.this.name
}

output "host" {
  description = "IP privada del endpoint principal."
  value       = google_redis_instance.this.host
}

output "port" {
  description = "Puerto del endpoint principal."
  value       = google_redis_instance.this.port
}

output "server_ca_certs" {
  description = "Certificados de la CA de la instancia, para validar TLS desde los clientes (son públicos)."
  value       = google_redis_instance.this.server_ca_certs
}

# Las dos siguientes repiten entradas: sirven para que las raíces prueben que
# pasaron la llave y la red correctas.
output "kms_key" {
  description = "Llave KMS que cifra la instancia."
  value       = google_redis_instance.this.customer_managed_key
}

output "network" {
  description = "VPC desde la que se alcanza la instancia."
  value       = google_redis_instance.this.authorized_network
}
