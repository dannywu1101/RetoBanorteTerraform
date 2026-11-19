output "keyring_id" {
  description = "ID del keyring."
  value       = google_kms_key_ring.this.id
}

output "key_ids" {
  description = "ID de cada llave por nombre; es lo que piden Cloud SQL, Storage, GKE y Secret Manager para CMEK."
  value       = { for k, v in google_kms_crypto_key.this : k => v.id }
}
