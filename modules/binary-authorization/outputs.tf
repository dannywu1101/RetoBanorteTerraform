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
  description = "Versión más nueva de la llave: con ella se firma."
  value       = data.google_kms_crypto_key_version.signer[tostring(max(var.signing_key_versions...))].name
}

output "trusted_key_versions" {
  description = "Versiones de la llave que el attestor acepta."
  value       = var.signing_key_versions
}

output "note_name" {
  description = "Nota de Container Analysis donde se guardan las firmas."
  value       = google_container_analysis_note.this.name
}
