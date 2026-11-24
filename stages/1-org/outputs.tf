# Lo que necesitan las etapas siguientes (4-projects sobre todo).

output "org_id" {
  description = "ID numérico de la organización."
  value       = var.org_id
}

output "folder_ids" {
  description = "ID de cada carpeta por clave (bootstrap, common, dev, qa, prod), con la forma folders/<n>."
  value       = module.folders.folder_ids
}

output "group_emails" {
  description = "Correo de cada grupo gcp-*, los cree Terraform o los administre Banorte."
  value       = local.group_emails
}

output "logs_project_id" {
  description = "ID del proyecto central de logs."
  value       = module.logs_project.project_id
}

output "logs_bucket" {
  description = "Bucket con los logs de toda la organización (CMEK, retención limitada)."
  value       = module.logs_bucket.name
}

output "org_policy_names" {
  description = "Nombre completo de cada política de organización, por constraint."
  value       = module.org_policies.policy_names
}
