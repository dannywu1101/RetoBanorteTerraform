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

# Política de retención (control CIS 2.3). Por defecto NO se crea: el bucket
# queda igual que antes de existir esta variable.
#
# Qué hace: ningún objeto se puede borrar ni sobrescribir hasta cumplir `days`
# desde que se creó.
#
# `is_locked = true` pone el candado (Bucket Lock) y es IRREVERSIBLE:
#   - la política ya no se puede quitar ni acortar, solo alargar;
#   - el bucket no se puede borrar mientras tenga objetos dentro del plazo. Si
#     recibe objetos todos los días (logs), en la práctica queda permanente y
#     `terraform destroy` de la raíz que lo llama deja de poder terminar;
#   - `force_destroy` no ayuda: Terraform intenta vaciar el bucket y GCS rechaza
#     el borrado de cada objeto que siga dentro del plazo;
#   - volver a `is_locked = false` en el código no quita el candado: el
#     proveedor planea RECREAR el bucket, y ese borrado falla por lo anterior.
#
# Relación con `retention_days` (la regla de ciclo de vida que borra): el ciclo
# de vida no puede borrar un objeto que sigue bajo retención; GCS lo deja y lo
# borra cuando cumple el plazo. Por eso la retención no puede durar más que la
# edad de borrado: con retention_days = 30 y retención de 90, los objetos
# vivirían 90 días y `retention_days` mentiría (y el costo sería el triple).
# Regla: days <= retention_days. Iguales es lo normal para logs (se guardan N
# días sin poder tocarse y al día N se borran). Menor también es coherente.
# Sin `retention_days` no hay borrado que contradecir y cualquier plazo vale.
variable "retention_policy" {
  description = "Política de retención: `days` es el plazo en que ningún objeto se puede borrar ni sobrescribir; `is_locked = true` pone el candado (Bucket Lock), que es IRREVERSIBLE. null = sin política."
  type = object({
    days      = optional(number)
    is_locked = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.retention_policy == null || try(var.retention_policy.days != null, false)
    error_message = "retention_policy necesita `days`: no se puede pedir retención ni candado sin periodo."
  }

  # 36 500 días son casi 100 años, el máximo que acepta Cloud Storage.
  validation {
    condition     = try(var.retention_policy.days, null) == null || try(var.retention_policy.days >= 1 && var.retention_policy.days <= 36500 && floor(var.retention_policy.days) == var.retention_policy.days, false)
    error_message = "retention_policy.days debe ser un número entero de días entre 1 y 36500."
  }

  validation {
    condition     = try(var.retention_policy.days, null) == null || var.retention_days == null || try(var.retention_policy.days <= var.retention_days, false)
    error_message = "retention_policy.days no puede ser mayor que retention_days: un objeto bajo retención no se puede borrar, así que el ciclo de vida no lo borraría a la edad que promete."
  }
}

variable "force_destroy" {
  description = "Permite borrar el bucket aunque tenga objetos. Solo para dev en sandbox; nunca en prod. Con `retention_policy` no sirve para los objetos que sigan dentro del plazo: GCS rechaza su borrado."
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
