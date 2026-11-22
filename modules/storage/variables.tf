variable "project_id" {
  description = "Proyecto del bucket."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "name" {
  description = "Nombre del bucket (único en todo GCS). Convención: bnt-<entorno>-app-<uso>-<número de proyecto>."
  type        = string

  validation {
    condition     = can(regex("^bnt-[a-z0-9][a-z0-9-]{1,57}[a-z0-9]$", var.name))
    error_message = "El nombre debe empezar con 'bnt-' y usar 6-63 caracteres en minúsculas, dígitos y guiones."
  }
}

variable "location" {
  description = "Región del bucket. Debe coincidir con la región de la llave KMS."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.location)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "kms_key" {
  description = "Llave KMS del bucket (salida kms_keys[...][\"gcs\"] de 2-security)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

variable "noncurrent_versions" {
  description = "Cuántas versiones anteriores de cada objeto se conservan antes de borrarlas."
  type        = number
  default     = 5

  validation {
    condition     = var.noncurrent_versions >= 1 && var.noncurrent_versions <= 100
    error_message = "Conserva entre 1 y 100 versiones."
  }
}

variable "retention_days" {
  description = "Días que se conservan los objetos antes de borrarse (p. ej. 30 para logs). null = sin límite."
  type        = number
  default     = null

  validation {
    condition     = var.retention_days == null || try(var.retention_days >= 1, false)
    error_message = "retention_days debe ser al menos 1."
  }
}

variable "force_destroy" {
  description = "Permite borrar el bucket aunque tenga objetos. Solo para dev en sandbox; nunca en prod."
  type        = bool
  default     = false
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner, cost_center y managed_by."
  }

  validation {
    condition     = lookup(var.labels, "managed_by", "") == "terraform"
    error_message = "labels.managed_by debe ser 'terraform'."
  }
}
