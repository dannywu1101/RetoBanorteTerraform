variable "compute_mig_image" {
  description = "ID de una imagen endurecida para el MIG regional. Null deja el grupo apagado."
  type        = string
  default     = null
}

module "compute_mig" {
  source = "../../../../modules/compute-mig"
  count  = var.compute_mig_image == null ? 0 : 1

  project_id   = local.project_id
  name         = "bnt-prod-app-mig"
  region       = local.region
  subnetwork   = local.network.subnets["usc1"].self_link
  source_image = var.compute_mig_image
  kms_key      = local.keys["gke"]
  labels       = local.labels
}

output "compute_mig_name" {
  description = "Nombre del MIG regional. Null cuando está apagado."
  value       = one(module.compute_mig[*].name)
}
