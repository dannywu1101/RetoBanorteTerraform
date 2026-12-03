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

# Camino seguro para una organización nueva (ADR 0028). Estas constraints no
# admiten modo de prueba (ver policies.tf).
variable "org_policies_enabled" {
  description = "true = se crean las políticas de organización de policies.tf. false = ninguna (solo carpetas, permisos y logs)."
  type        = bool
  default     = true
}

variable "org_policies_excluded" {
  description = "Constraints de policies.tf que se dejan fuera (alcance mínimo), p. ej. [\"gcp.resourceLocations\"] si la creación de un recurso falla por ubicación. Vacío = las 7."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([for c in var.org_policies_excluded : contains([
      "iam.disableServiceAccountKeyCreation",
      "compute.skipDefaultNetworkCreation",
      "sql.restrictPublicIp",
      "storage.publicAccessPrevention",
      "iam.disableServiceAccountKeyUpload",
      "compute.vmExternalIpAccess",
      "gcp.resourceLocations",
    ], c)])
    error_message = "org_policies_excluded solo admite las 7 constraints de policies.tf."
  }
}

variable "existing_org_policies" {
  description = "Constraints que la organización YA tiene como política (gcloud org-policies list --organization=<org_id>). Las que coincidan con policies.tf se importan en vez de crearse (evita el 409 de secure by default)."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.existing_org_policies : can(regex("^[a-zA-Z]+\\.[a-zA-Z0-9.]+$", c))])
    error_message = "Cada constraint va sin el prefijo constraints/, p. ej. iam.disableServiceAccountKeyUpload."
  }
}

# Los ID de proyecto son globales y uno borrado no se puede reusar por un
# tiempo: si bnt-common-logs-01 está tomado, se sube el consecutivo.
variable "logs_project_sequence" {
  description = "Consecutivo del ID del proyecto de logs (bnt-common-logs-<nn>)."
  type        = number
  default     = 1

  validation {
    condition     = var.logs_project_sequence >= 1 && var.logs_project_sequence <= 99 && var.logs_project_sequence == floor(var.logs_project_sequence)
    error_message = "logs_project_sequence debe ser un entero de 1 a 99."
  }
}
