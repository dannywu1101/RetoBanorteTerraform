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
