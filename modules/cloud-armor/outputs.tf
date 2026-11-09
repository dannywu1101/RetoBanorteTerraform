output "policy_id" {
  description = "ID de la política de Cloud Armor."
  value       = google_compute_security_policy.this.id
}

output "policy_self_link" {
  description = "Self-link de la política; va en security_policy del backend service del balanceador global (sprint 6)."
  value       = google_compute_security_policy.this.self_link
}

output "policy_name" {
  description = "Nombre de la política de Cloud Armor."
  value       = google_compute_security_policy.this.name
}
