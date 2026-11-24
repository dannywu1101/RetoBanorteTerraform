# Salidas para 5-workloads (dónde desplegar) y para quien revise el perímetro.

output "project_ids" {
  description = "ID de cada proyecto por alias (dev, qa, prod)."
  value       = { for k, m in module.projects : k => m.project_id }
}

output "project_numbers" {
  description = "Número de cada proyecto por alias; lo piden VPC Service Controls y los service agents."
  value       = { for k, m in module.projects : k => m.project_number }
}

output "perimeter_name" {
  description = "Nombre del perímetro de VPC Service Controls de prod, o null si está apagado."
  value       = one(module.vpc_sc[*].perimeter_name)
}

output "vpc_sc_dry_run" {
  description = "true si el perímetro solo audita, false si bloquea; null si no hay perímetro."
  value       = one(module.vpc_sc[*].dry_run)
}
