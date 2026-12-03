variable "organization_id" {
  description = "ID numérico de la organización de GCP. TODO: depende de la decisión pendiente 3 de CLAUDE.md (ID real de la organización); no tiene valor por defecto."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.organization_id))
    error_message = "organization_id debe ser numérico (solo el número, sin el prefijo organizations/)."
  }
}

variable "access_policy_id" {
  description = "ID numérico de una política de acceso (Access Context Manager) ya existente. null = el módulo crea la política de la organización (solo puede existir una por organización)."
  type        = string
  default     = null

  validation {
    condition     = var.access_policy_id == null || can(regex("^[0-9]+$", coalesce(var.access_policy_id, "x")))
    error_message = "access_policy_id debe ser null o numérico (sin el prefijo accessPolicies/)."
  }
}

variable "perimeter_name" {
  description = "Nombre del perímetro de servicio. La API solo admite letras, dígitos y guion bajo, y debe empezar con letra (por eso no lleva guiones)."
  type        = string
  default     = "bnt_prod_perimeter"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,49}$", var.perimeter_name))
    error_message = "perimeter_name debe empezar con letra, usar solo letras, dígitos y guion bajo (sin guiones) y tener hasta 50 caracteres."
  }
}

variable "project_numbers" {
  description = "Proyectos dentro del perímetro: alias => número de proyecto (no el ID). Normalmente solo los de prod; el número sale de 4-projects."
  type        = map(string)

  validation {
    condition     = length(var.project_numbers) >= 1
    error_message = "project_numbers debe incluir al menos un proyecto."
  }

  validation {
    condition     = alltrue([for n in values(var.project_numbers) : can(regex("^[0-9]+$", n))])
    error_message = "Cada valor de project_numbers debe ser el número del proyecto (solo dígitos), no su ID."
  }
}

variable "restricted_services" {
  description = "APIs de Google que el perímetro restringe. Las cinco por defecto están en la lista oficial de productos soportados (cotejado el 2 dic 2026)."
  type        = set(string)
  default = [
    "sqladmin.googleapis.com",
    "storage.googleapis.com",
    "redis.googleapis.com",
    "file.googleapis.com",
    "secretmanager.googleapis.com",
  ]

  validation {
    condition     = alltrue([for s in var.restricted_services : can(regex("^[a-z0-9-]+\\.googleapis\\.com$", s))])
    error_message = "Cada servicio de restricted_services debe terminar en .googleapis.com (por ejemplo storage.googleapis.com)."
  }
}

variable "ingress_identities" {
  description = "Cuentas que pueden entrar al perímetro desde fuera (alias => serviceAccount:<correo>), por ejemplo la cuenta de apply del pipeline. Vacío = nadie entra."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for m in values(var.ingress_identities) : startswith(m, "serviceAccount:")])
    error_message = "ingress_identities solo admite cuentas de servicio (serviceAccount:<correo>), nunca personas."
  }
}

variable "dry_run" {
  description = "true = el perímetro solo audita (spec con use_explicit_dry_run_spec; registra violaciones sin bloquear). false = lo aplica (status)."
  type        = bool
  default     = true
}
