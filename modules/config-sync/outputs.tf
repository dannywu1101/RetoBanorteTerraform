output "membership_id" {
  description = "Membresía del clúster en la fleet."
  value       = google_gke_hub_membership.this.membership_id
}

output "synced_package" {
  description = "Paquete que el clúster jala, con su digest."
  value       = "${var.package}@${var.package_digest}"
}

output "service_account" {
  description = "Cuenta con la que Config Sync lee el paquete."
  value       = google_service_account.reconciler.email
}
