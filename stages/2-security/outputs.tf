# Lo que consumen 3-networks (secreto de la VPN) y 5-workloads (llaves CMEK).

output "kms_keys" {
  description = "IDs de las llaves por keyring y propósito, p. ej. kms_keys[\"prod-usc1\"][\"sql\"]."
  value       = { for k, m in module.kms : k => m.key_ids }
}

output "kms_keyrings" {
  description = "IDs de los keyrings."
  value       = { for k, m in module.kms : k => m.keyring_id }
}

output "vpn_psk_secret_id" {
  description = "ID del secreto de la clave de la VPN; va en vpn_shared_secret_id de 3-networks/shared."
  value       = google_secret_manager_secret.vpn_psk.id
}

output "binauthz_attestor_id" {
  description = "ID del attestor de Binary Authorization; lo usa quien firma las imágenes."
  value       = module.binary_authorization.attestor_id
}

output "binauthz_signing_key_version" {
  description = "Versión de la llave de KMS con la que se firman las imágenes."
  value       = module.binary_authorization.signing_key_version
}

output "binauthz_trusted_key_versions" {
  description = "Versiones de la llave de firma que el attestor acepta."
  value       = module.binary_authorization.trusted_key_versions
}

output "image_repository_url" {
  description = "Ruta del repositorio de imágenes para docker push/pull; va en la variable de GitHub IMAGE_REPOSITORY."
  value       = module.images.url
}

output "config_repository_url" {
  description = "Ruta del repositorio de paquetes de manifiestos; va en la variable de GitHub CONFIG_REPOSITORY."
  value       = module.config_packages.url
}
