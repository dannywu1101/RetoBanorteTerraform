output "attestor_name" {
  description = "Nombre del attestor."
  value       = google_binary_authorization_attestor.this.name
}

output "attestor_id" {
  description = "ID del attestor (projects/<proyecto>/attestors/<nombre>); es lo que pide gcloud al firmar."
  value       = local.attestor_id

  depends_on = [google_binary_authorization_attestor.this]
}

output "signing_key_id" {
  description = "ID de la llave de firma."
  value       = google_kms_crypto_key.signer.id
}

output "signing_key_version" {
  description = "Versión de la llave con la que se firma (la que el attestor reconoce)."
  value       = data.google_kms_crypto_key_version.signer.name
}

output "note_name" {
  description = "Nota de Container Analysis donde se guardan las firmas."
  value       = google_container_analysis_note.this.name
}
