# No hay salida auth_string: la contraseña no debe circular por las salidas
# (aunque quede en el estado; ADR 0017). Quien la necesite la lee del secreto
# de auth_secret_id con su propia identidad.

output "auth_secret_id" {
  description = "Nombre del secreto de Secret Manager con la contraseña de AUTH (nunca su valor). null si no se creó."
  value       = one(google_secret_manager_secret.auth[*].secret_id)
}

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

output "auth_secret_kms_key" {
  description = "Llave KMS que cifra el secreto de la contraseña (null si no se creó)."
  value       = one(flatten([for s in google_secret_manager_secret.auth : [for r in s.replication[0].user_managed[0].replicas : r.customer_managed_encryption[0].kms_key_name]]))
}

output "auth_secret_accessors" {
  description = "Quién puede leer el secreto de la contraseña, como alias => miembro (vacío si no se creó)."
  value       = { for k, m in google_secret_manager_secret_iam_member.auth_accessor : k => "${m.role} ${m.member}" }
}
