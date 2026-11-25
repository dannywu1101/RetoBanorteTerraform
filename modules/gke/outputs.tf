output "cluster_name" {
  description = "Nombre del clúster."
  value       = google_container_cluster.this.name
}

output "cluster_id" {
  description = "ID del clúster."
  value       = google_container_cluster.this.id
}

output "workload_identity_pool" {
  description = "Pool de Workload Identity del clúster (<proyecto>.svc.id.goog); lo usan las cuentas de las aplicaciones."
  value       = "${var.project_id}.svc.id.goog"

  # El pool lo crea GKE junto con el clúster. Sin esta dependencia, quien use
  # esta salida (p. ej. un permiso workloadIdentityUser) se crearía en paralelo
  # con el clúster y fallaría con "Identity Pool does not exist".
  depends_on = [google_container_cluster.this]
}

output "pods_cidr" {
  description = "Rango de IP de los pods, leído del clúster (el rango secundario de pods_range_name)."
  value       = google_container_cluster.this.ip_allocation_policy[0].cluster_ipv4_cidr_block
}

output "node_service_account" {
  description = "Cuenta de servicio de los nodos."
  value       = google_service_account.nodes.email
}

output "dns_endpoint" {
  description = "Endpoint DNS del plano de control (para kubectl con identidad de Google)."
  value       = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
}

# Cómo está abierto el plano de control, leído del recurso (no de las
# variables). Lo usan las pruebas de las raíces para comprobar lo que de verdad
# le llega al clúster.
output "control_plane_access" {
  description = "Acceso al plano de control: dns_external_traffic (el endpoint DNS acepta tráfico desde fuera de Google Cloud) y authorized_cidrs (número de redes autorizadas en el endpoint por IP)."
  value = {
    dns_external_traffic = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic
    authorized_cidrs     = length(google_container_cluster.this.master_authorized_networks_config[0].cidr_blocks)
  }
}
