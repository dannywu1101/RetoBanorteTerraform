# TODO(Banorte): ID real de la organización (decisión pendiente 3 de CLAUDE.md,
# sección 7). No se asume un valor.
variable "org_id" {
  description = "ID numérico de la organización de GCP, sin el prefijo organizations/."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id debe ser solo el número de la organización, sin 'organizations/'."
  }
}

# TODO(Banorte): cuenta de facturación real (decisión pendiente 3).
variable "billing_account" {
  description = "Cuenta de facturación del proyecto de logs, con el formato XXXXXX-XXXXXX-XXXXXX."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
  }
}

# TODO(Banorte): dominio real de los grupos (decisión pendiente 4).
variable "groups_domain" {
  description = "Dominio de los cuatro grupos gcp-*; sus correos son <grupo>@<groups_domain>."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.groups_domain))
    error_message = "groups_domain debe ser un dominio válido en minúsculas, p. ej. example.com."
  }
}

# TODO(Banorte): integrantes reales de los grupos (decisión pendiente 4).
variable "group_members" {
  description = "Integrantes de cada grupo: nombre del grupo => lista de correos. Solo se usa si manage_groups es true; si los grupos los administra Banorte, pásalo vacío ({})."
  type        = map(list(string))

  validation {
    condition     = alltrue([for g in keys(var.group_members) : contains(["gcp-org-admins", "gcp-red-admins", "gcp-seguridad-admins", "gcp-desarrolladores"], g)])
    error_message = "Las claves de group_members deben ser gcp-org-admins, gcp-red-admins, gcp-seguridad-admins o gcp-desarrolladores."
  }

  validation {
    condition     = alltrue(flatten([for members in values(var.group_members) : [for m in members : can(regex("^[^@\\s]+@[^@\\s]+\\.[a-z]{2,}$", m))]]))
    error_message = "Cada integrante debe ser un correo válido."
  }

  validation {
    condition     = alltrue([for members in values(var.group_members) : length(members) == length(toset(members))])
    error_message = "Un grupo no puede repetir integrantes."
  }
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo (regla de etiquetas de GCP)."
  }
}

variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se lee la cuenta de apply del pipeline cuando pipeline_org_roles no está vacío."
  type        = string
}

variable "manage_groups" {
  description = "true = Terraform crea los cuatro grupos y sus integrantes. false = los administra Banorte y aquí solo se referencian por correo."
  type        = bool
  default     = true
}

variable "pipeline_org_roles" {
  description = "Roles a nivel de organización para la cuenta de apply del pipeline (bnt-common-tf-apply). Vacío = ninguno. Qué roles necesita está sin decidir (ver README)."
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Días que se conservan los logs centralizados."
  type        = number
  default     = 30
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "org"
}

variable "owner" {
  description = "Etiqueta owner."
  type        = string
  default     = "gcp-org-admins"
}
