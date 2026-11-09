output "network_id" {
  description = "ID de la VPC del hub."
  value       = google_compute_network.this.id
}

output "network_self_link" {
  description = "Self-link de la VPC del hub; lo usan los spokes para el peering."
  value       = google_compute_network.this.self_link
}

output "network_name" {
  description = "Nombre de la VPC del hub."
  value       = google_compute_network.this.name
}

output "subnets" {
  description = "Subredes del hub por alias: id, self_link, nombre, región y CIDR."
  value = {
    for k, s in google_compute_subnetwork.this : k => {
      id        = s.id
      self_link = s.self_link
      name      = s.name
      region    = s.region
      cidr      = s.ip_cidr_range
    }
  }
}

output "router_name" {
  description = "Nombre del Cloud Router del hub (para la HA VPN)."
  value       = google_compute_router.vpn.name
}

output "router_region" {
  description = "Región del Cloud Router del hub."
  value       = google_compute_router.vpn.region
}

output "onprem_forwarding_zone_name" {
  description = "Nombre de la zona de reenvío al DNS on-prem, o null si aún no se define el dominio."
  value       = one(google_dns_managed_zone.onprem_forwarding[*].name)
}

output "dns_inbound_policy_name" {
  description = "Nombre de la política DNS de reenvío entrante."
  value       = google_dns_policy.inbound.name
}
