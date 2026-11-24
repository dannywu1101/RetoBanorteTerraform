variable "folder_key" {
  description = "Clave de la carpeta donde vive el proyecto; forma parte del ID (bnt-<folder_key>-<function>-<nn>)."
  type        = string

  validation {
    condition     = contains(["bootstrap", "common", "dev", "qa", "prod"], var.folder_key)
    error_message = "folder_key debe ser bootstrap, common, dev, qa o prod."
  }
}

variable "function" {
  description = "Función del proyecto dentro del ID, p. ej. app o net-hub."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}$", var.function))
    error_message = "function debe empezar con letra minúscula y tener de 2 a 15 caracteres (minúsculas, dígitos y guiones)."
  }
}

variable "sequence" {
  description = "Número consecutivo del ID, con dos dígitos (01 a 99). null omite el sufijo (caso bnt-common-net-hub)."
  type        = number
  default     = 1

  validation {
    condition     = var.sequence == null || (var.sequence >= 1 && var.sequence <= 99 && var.sequence == floor(var.sequence))
    error_message = "sequence debe ser un entero de 1 a 99, o null para omitir el sufijo."
  }
}

variable "folder_id" {
  description = "Carpeta padre del proyecto, con el formato folders/<número>. TODO: el número real sale de 1-org (no existe organización aún)."
  type        = string

  validation {
    condition     = can(regex("^folders/[0-9]+$", var.folder_id))
    error_message = "folder_id debe tener el formato folders/<número>."
  }
}

variable "billing_account" {
  description = "Cuenta de facturación, con el formato XXXXXX-XXXXXX-XXXXXX. TODO: valor real pendiente (CLAUDE.md, sección 7, punto 3)."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
  }
}

variable "apis" {
  description = "APIs de Google que se habilitan en el proyecto. No se deshabilitan al destruir."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.apis : can(regex("^[a-z0-9-]+\\.googleapis\\.com$", a))])
    error_message = "Cada API debe terminar en .googleapis.com, p. ej. compute.googleapis.com."
  }
}

variable "shared_vpc_host_project" {
  description = "ID del proyecto host de Shared VPC al que se adjunta este proyecto. null no adjunta."
  type        = string
  default     = null

  validation {
    condition     = var.shared_vpc_host_project == null || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", coalesce(var.shared_vpc_host_project, "x")))
    error_message = "shared_vpc_host_project debe ser un ID de proyecto de GCP válido o null."
  }
}

variable "deletion_policy" {
  description = "Qué pasa con el proyecto al destruirlo: PREVENT (lo impide), ABANDON (lo deja en GCP) o DELETE (lo borra)."
  type        = string
  default     = "PREVENT"

  validation {
    condition     = contains(["PREVENT", "ABANDON", "DELETE"], var.deletion_policy)
    error_message = "deletion_policy debe ser PREVENT, ABANDON o DELETE."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte. labels.env debe coincidir con folder_key."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner, cost_center y managed_by."
  }

  validation {
    condition     = lookup(var.labels, "managed_by", "") == "terraform"
    error_message = "labels.managed_by debe ser 'terraform'."
  }

  validation {
    condition     = lookup(var.labels, "env", "") == var.folder_key
    error_message = "labels.env debe ser igual a folder_key."
  }
}
