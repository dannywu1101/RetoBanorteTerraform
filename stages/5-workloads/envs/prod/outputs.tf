output "gke_cluster" {
  description = "Nombre del clúster GKE."
  value       = module.gke.cluster_name
}

output "gke_dr_cluster" {
  description = "Nombre del clúster GKE de DR en us-east4, o null si está apagado (dr_cluster_enabled)."
  value       = one(module.gke_dr[*].cluster_name)

  # Si la red de prod se aplicó antes de reservar los rangos de us-east4, el
  # plan falla aquí con un mensaje claro en vez de fallar GKE a media creación.
  precondition {
    condition     = !var.dr_cluster_enabled || length(local.dr_missing_ranges) == 0
    error_message = "La subred de prod en us-east4 no tiene los rangos de GKE (${join(", ", local.dr_missing_ranges)}): aplica antes stages/3-networks/envs/prod."
  }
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
