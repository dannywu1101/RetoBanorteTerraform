output "policy_type" {
  description = "Tipo de política aplicada: network o hierarchical."
  value       = var.use_hierarchical_policy ? "hierarchical" : "network"
}

output "policy_id" {
  description = "ID de la política de firewall creada."
  value       = var.use_hierarchical_policy ? google_compute_firewall_policy.this[0].id : google_compute_network_firewall_policy.this[0].id
}

output "policy_name" {
  description = "Nombre de la política de firewall."
  value       = "${local.name_prefix}-fw-policy"
}

output "rule_priorities" {
  description = "Reglas activas y su prioridad (nombre => prioridad)."
  value       = { for name, r in local.rules : name => r.priority }
}
