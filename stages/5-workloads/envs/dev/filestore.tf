variable "filestore_enabled" {
  description = "Crea la instancia privada de Filestore de dev. Apagada por defecto para evitar costo continuo."
  type        = bool
  default     = false
}

module "filestore" {
  source = "../../../../modules/filestore"
  count  = var.filestore_enabled ? 1 : 0

  project_id          = local.project_id
  name                = "bnt-dev-app-filestore"
  location            = "${local.region}-a"
  network_id          = local.network.network_id
  psa_connection      = local.network.psa_connection_peering
  kms_key             = local.keys.filestore
  nfs_ip_ranges       = [local.network.subnets["usc1"].cidr]
  deletion_protection = var.deletion_protection
  labels              = local.labels
}

output "filestore_export_path" {
  description = "Ruta privada del recurso compartido NFS. Null mientras Filestore esté apagado."
  value       = one(module.filestore[*].export_path)
}
