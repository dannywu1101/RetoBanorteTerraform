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
