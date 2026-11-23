output "instance_name" {
  description = "Nombre de la VM."
  value       = google_compute_instance.this.name
}

output "zone" {
  description = "Zona de la VM."
  value       = google_compute_instance.this.zone
}

output "internal_ip" {
  description = "IP privada de la VM."
  value       = google_compute_instance.this.network_interface[0].network_ip
}

output "endpoint" {
  description = "URL interna de la API de Ollama. Solo alcanzable desde la red del entorno."
  value       = "http://${google_compute_instance.this.network_interface[0].network_ip}:${local.port}"
}

output "service_account" {
  description = "Cuenta de servicio de la VM."
  value       = google_service_account.this.email
}
