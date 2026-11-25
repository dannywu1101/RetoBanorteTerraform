output "network_id" {
  description = "ID de la VPC del spoke."
  value       = google_compute_network.this.id
}

output "network_self_link" {
  description = "Self-link de la VPC del spoke."
  value       = google_compute_network.this.self_link
}

output "network_name" {
  description = "Nombre de la VPC del spoke."
  value       = google_compute_network.this.name
}

output "subnets" {
  description = "Subredes por alias: id, self_link, nombre, región, CIDR y nombres de los rangos secundarios (para GKE)."
  value = {
    for k, s in google_compute_subnetwork.this : k => {
      id                    = s.id
      self_link             = s.self_link
      name                  = s.name
      region                = s.region
      cidr                  = s.ip_cidr_range
      secondary_range_names = [for r in s.secondary_ip_range : r.range_name]
    }
  }
}

output "proxy_only_subnets" {
  description = "Subredes proxy-only por alias: id, self_link, nombre, región y CIDR."
  value = {
    for k, s in google_compute_subnetwork.proxy_only : k => {
      id        = s.id
      self_link = s.self_link
      name      = s.name
      region    = s.region
      cidr      = s.ip_cidr_range
    }
  }
}

output "psa_range_name" {
  description = "Nombre del rango reservado para Private Service Access, o null si no se creó."
  value       = one(google_compute_global_address.psa[*].name)
}

output "psa_connection_peering" {
  description = "Nombre del peering de Private Service Access, o null si no se creó. Cloud SQL y Memorystore deben depender de esta conexión."
  value       = one(google_service_networking_connection.psa[*].peering)
}

output "nat_names" {
  description = "Nombre del Cloud NAT por región."
  value       = { for k, n in google_compute_router_nat.this : k => n.name }
}

output "peering_names" {
  description = "Nombres de los dos lados del peering con el hub."
  value = {
    spoke_to_hub = google_compute_network_peering.spoke_to_hub.name
    hub_to_spoke = google_compute_network_peering.hub_to_spoke.name
  }
}

output "shared_vpc_host_enabled" {
  description = "Indica si el proyecto quedó como host de Shared VPC."
  value       = var.enable_shared_vpc_host
}

output "dns_logging_policy_name" {
  description = "Nombre de la política de DNS que registra las consultas del spoke (null si enable_dns_logging = false)."
  value       = one(google_dns_policy.logging[*].name)
}
