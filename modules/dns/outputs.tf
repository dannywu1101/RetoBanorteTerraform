output "private_zone_name" {
  description = "Nombre de la zona privada del entorno; aquí se crean los registros de las cargas."
  value       = google_dns_managed_zone.private.name
}

output "private_zone_dns_name" {
  description = "Dominio de la zona privada del entorno."
  value       = google_dns_managed_zone.private.dns_name
}

output "googleapis_zone_name" {
  description = "Nombre de la zona privada googleapis.com."
  value       = google_dns_managed_zone.googleapis.name
}

output "onprem_peering_zone_name" {
  description = "Nombre de la zona de peering hacia el hub, o null si no hay dominio on-prem."
  value       = one(google_dns_managed_zone.onprem_peering[*].name)
}
