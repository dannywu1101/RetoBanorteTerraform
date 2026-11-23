output "ip_address" {
  description = "IP privada del balanceador."
  value       = google_compute_address.this.address
}

output "forwarding_rule_ids" {
  description = "IDs de las reglas de reenvío por listener (http, https)."
  value       = { for k, r in google_compute_forwarding_rule.this : k => r.id }
}

output "url_map_id" {
  description = "ID del mapa de URL."
  value       = google_compute_region_url_map.this.id
}

output "backend_service_id" {
  description = "ID del servicio de backend."
  value       = google_compute_region_backend_service.this.id
}

output "health_check_id" {
  description = "ID del health check, o null con NEG serverless."
  value       = one(google_compute_region_health_check.this[*].id)
}

# Las cuatro siguientes repiten entradas: sirven para que las raíces prueben
# que pasaron la red, las subredes y los backends correctos.
output "network" {
  description = "VPC de las reglas de reenvío del balanceador."
  value       = one(distinct([for r in google_compute_forwarding_rule.this : r.network]))
}

output "subnetwork" {
  description = "Subred de la que sale la IP del balanceador."
  value       = google_compute_address.this.subnetwork
}

output "proxy_only_subnet_id" {
  description = "ID de la subred proxy-only a la que se encadena el despliegue."
  value       = terraform_data.proxy_only_ready.input
}

output "backend_groups" {
  description = "NEG que reciben el tráfico del servicio de backend."
  value       = toset([for b in google_compute_region_backend_service.this.backend : b.group])
}
