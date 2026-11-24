output "access_policy_id" {
  description = "ID numérico de la política de acceso que contiene el perímetro (la creada o la recibida)."
  value       = local.access_policy_id
}

output "perimeter_name" {
  description = "Nombre del perímetro de servicio."
  value       = var.perimeter_name
}

output "dry_run" {
  description = "true si el perímetro solo audita; false si bloquea."
  value       = var.dry_run
}
