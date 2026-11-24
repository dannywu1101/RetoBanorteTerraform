variable "parent" {
  description = "Dónde se aplican las políticas: organizations/<n>, folders/<n> o projects/<id>."
  type        = string

  validation {
    condition     = can(regex("^(organizations/[0-9]+|folders/[0-9]+|projects/[a-z][a-z0-9-]{4,28}[a-z0-9])$", var.parent))
    error_message = "parent debe ser organizations/<número>, folders/<número> o projects/<id>."
  }
}

variable "boolean_constraints" {
  description = "Constraints booleanas que se fuerzan (enforce = TRUE), sin el prefijo constraints/. Las políticas extra de la decisión 5 las pasa la raíz 1-org."
  type        = set(string)
  default = [
    "iam.disableServiceAccountKeyCreation",
    "compute.skipDefaultNetworkCreation",
  ]

  validation {
    condition     = alltrue([for c in var.boolean_constraints : can(regex("^[a-zA-Z]+\\.[a-zA-Z0-9.]+$", c))])
    error_message = "Cada constraint debe escribirse sin el prefijo 'constraints/' y con la forma servicio.nombre, p. ej. iam.disableServiceAccountKeyCreation."
  }
}

variable "deny_all_constraints" {
  description = "Constraints de lista a las que se les niega todo valor (deny_all = TRUE), sin el prefijo constraints/."
  type        = set(string)
  default     = ["compute.vmExternalIpAccess"]

  validation {
    condition     = alltrue([for c in var.deny_all_constraints : can(regex("^[a-zA-Z]+\\.[a-zA-Z0-9.]+$", c))])
    error_message = "Cada constraint debe escribirse sin el prefijo 'constraints/' y con la forma servicio.nombre, p. ej. compute.vmExternalIpAccess."
  }
}

variable "allowed_locations" {
  description = "Regiones permitidas para crear recursos (gcp.resourceLocations). Lista vacía = no se crea la política."
  type        = list(string)
  default     = ["us-central1", "us-east4"]

  validation {
    condition     = alltrue([for r in var.allowed_locations : contains(["us-central1", "us-east4"], r)])
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "dry_run" {
  description = "true = las políticas solo se auditan (dry_run_spec) y no se aplican."
  type        = bool
  default     = false
}
