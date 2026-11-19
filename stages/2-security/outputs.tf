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
