variable "scope" {
  description = "Nivel donde se dan los permisos: folder, organization o project."
  type        = string
  default     = "folder"

  validation {
    condition     = contains(["folder", "organization", "project"], var.scope)
    error_message = "scope debe ser folder, organization o project."
  }
}

variable "target_id" {
  description = "Destino de los permisos: folders/<n>, organizations/<n> o ID de proyecto, según scope. TODO: los IDs reales dependen de 1-org (decisiones pendientes 2 y 3 de CLAUDE.md)."
  type        = string

  validation {
    condition = lookup({
      folder       = can(regex("^folders/[0-9]+$", var.target_id))
      organization = can(regex("^organizations/[0-9]+$", var.target_id))
      project      = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.target_id))
    }, var.scope, true)
    error_message = "target_id no corresponde a scope: use folders/<n> para folder, organizations/<n> para organization o un ID de proyecto para project."
  }
}

variable "bindings" {
  description = "Permisos por alias: alias => { member, roles }. El alias es fijo para que el plan funcione aunque el miembro aún no se conozca. Solo grupos y cuentas de servicio (CLAUDE.md §3.2)."
  type = map(object({
    member = string
    roles  = list(string)
  }))

  validation {
    condition     = alltrue([for b in values(var.bindings) : can(regex("^(group|serviceAccount):[^ ]+$", b.member))])
    error_message = "member debe empezar con 'group:' o 'serviceAccount:'. Los permisos no se dan a personas."
  }

  validation {
    condition     = alltrue([for b in values(var.bindings) : alltrue([for r in b.roles : can(regex("^(roles/[A-Za-z0-9_.]+|projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/roles/[A-Za-z0-9_.]+|organizations/[0-9]+/roles/[A-Za-z0-9_.]+)$", r)) && !contains(["roles/owner", "roles/editor", "roles/viewer"], r)])])
    error_message = "Los roles deben ser 'roles/...' o roles personalizados (projects/<id>/roles/... u organizations/<n>/roles/...) y no pueden ser los básicos roles/owner, roles/editor ni roles/viewer."
  }

  validation {
    condition     = alltrue([for b in values(var.bindings) : length(b.roles) == length(toset(b.roles))])
    error_message = "Un alias no puede repetir roles."
  }
}
