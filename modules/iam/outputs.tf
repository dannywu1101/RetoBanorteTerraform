output "bindings" {
  description = "Permisos concedidos: clave '<alias>/<rol>' => { member, role }."
  value       = local.members
}
