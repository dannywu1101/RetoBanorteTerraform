output "gke_cluster" {
  description = "Nombre del clúster GKE."
  value       = module.gke.cluster_name
}

output "sql_connection_name" {
  description = "Nombre de conexión de Cloud SQL para el Auth Proxy."
  value       = module.sql.connection_name
}

output "sql_private_ip" {
  description = "IP privada de Cloud SQL."
  value       = module.sql.private_ip
}

output "data_bucket" {
  description = "Bucket de datos de la aplicación."
  value       = module.data.name
}

output "app_service_account" {
  description = "Cuenta de la aplicación (Workload Identity: namespace app, cuenta de Kubernetes app)."
  value       = google_service_account.app.email
}

output "llm_endpoint" {
  description = "URL interna de la API del servidor LLM (null si está apagado)."
  value       = one(module.llm[*].endpoint)
}

output "llm_instance" {
  description = "Nombre de la VM del servidor LLM (null si está apagado)."
  value       = one(module.llm[*].instance_name)
}

output "llm_token_secret" {
  description = "ID del secreto con el token del servidor LLM, no su valor (null si está apagado)."
  value       = one(module.llm[*].token_secret_id)
}

output "redis_host" {
  description = "IP privada de Redis (null si está apagado). La contraseña no se expone: está en el secreto de redis_auth_secret_id (ADR 0017)."
  value       = one(module.redis[*].host)
}

output "redis_port" {
  description = "Puerto de Redis (null si está apagado). Con TLS es el 6378."
  value       = one(module.redis[*].port)
}

output "redis_auth_secret_id" {
  description = "Secreto de Secret Manager con la contraseña de Redis (solo el nombre; null si está apagado). Lo lee la cuenta de la app (ADR 0017)."
  value       = one(module.redis[*].auth_secret_id)
}

output "redis_server_ca_certs" {
  description = "Certificados de la CA de Redis, para que el cliente valide TLS (son públicos; null si está apagado)."
  value       = one(module.redis[*].server_ca_certs)
}

output "run_uri" {
  description = "URL del servicio de Cloud Run; solo responde desde la red de dev (null si está apagado)."
  value       = one(module.run[*].uri)
}

output "run_service_account" {
  description = "Cuenta con la que corre el servicio de Cloud Run (null si está apagado)."
  value       = one(module.run[*].service_account_email)
}

output "ilb_ip" {
  description = "IP privada del balanceador interno, puerto 80 (null si está apagado)."
  value       = one(module.ilb[*].ip_address)
}

output "onprem_probe_instance" {
  description = "Nombre de la VM sonda hacia la oficina simulada (null si está apagada). Su resultado se lee en la consola serie (PRUEBA-ONPREM)."
  value       = one(google_compute_instance.onprem_probe[*].name)
}
