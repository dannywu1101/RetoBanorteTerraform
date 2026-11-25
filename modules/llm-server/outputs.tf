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
  description = "URL interna de la API (nginx delante de Ollama). Solo alcanzable desde client_cidrs y con Authorization: Bearer <token>."
  value       = "http://${google_compute_instance.this.network_interface[0].network_ip}:${local.port}"
}

output "token_secret_id" {
  description = "ID del secreto con el token de acceso (no el valor). Quien esté en token_readers lo lee con secretmanager.versions.access."
  value       = local.token_secret_name

  depends_on = [google_secret_manager_secret.token]
}

output "client_cidrs" {
  description = "Rangos que el firewall deja entrar al puerto del LLM, leídos de la regla."
  value       = google_compute_network_firewall_policy_rule.allow_clients.match[0].src_ip_ranges
}

output "service_account" {
  description = "Cuenta de servicio de la VM."
  value       = google_service_account.this.email
}
