variable "project_id" {
  description = "Proyecto donde vive el keyring."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "keyring_name" {
  description = "Nombre del keyring, p. ej. bnt-prod-sec-usc1-kr. Los keyrings no se pueden borrar ni renombrar."
  type        = string

  validation {
    condition     = can(regex("^bnt-[a-z0-9-]+-kr$", var.keyring_name))
    error_message = "keyring_name debe empezar con 'bnt-' y terminar en '-kr'."
  }
}

variable "location" {
  description = "Región del keyring. Debe coincidir con la región de los datos que cifra."
  type        = string

  validation {
    condition     = contains(["us-central1", "us-east4"], var.location)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "keys" {
  description = "Llaves del keyring: nombre de la llave => { alias => miembro IAM } que puede cifrar y descifrar con ella (normalmente service agents de Google). El alias es fijo para que el plan funcione aunque el email del agente aún no se conozca."
  type        = map(map(string))

  validation {
    condition     = length(var.keys) > 0 && alltrue([for k in keys(var.keys) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Debe haber al menos una llave y sus nombres deben usar minúsculas, dígitos y guiones."
  }

  # Permisos solo a cuentas de servicio o grupos, nunca a personas (CLAUDE.md §3.2).
  validation {
    condition     = alltrue(flatten([for members in values(var.keys) : [for m in values(members) : can(regex("^(serviceAccount|group):[^@\\s]+@[^@\\s]+$", m))]]))
    error_message = "Los miembros deben ser serviceAccount:<email> o group:<email>; nunca user:."
  }
}

variable "rotation_period" {
  description = "Cada cuánto rotan las llaves, en segundos con sufijo s. CLAUDE.md fija 90 días como máximo (7776000s)."
  type        = string
  default     = "7776000s" # 90 días

  validation {
    condition     = can(regex("^[0-9]+s$", var.rotation_period)) && try(tonumber(trimsuffix(var.rotation_period, "s")) >= 86400 && tonumber(trimsuffix(var.rotation_period, "s")) <= 7776000, false)
    error_message = "La rotación debe estar entre 1 día (86400s) y 90 días (7776000s)."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte (se aplican a las llaves; los keyrings no admiten etiquetas)."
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
