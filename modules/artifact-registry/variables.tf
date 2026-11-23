variable "project_id" {
  description = "Proyecto donde vive el repositorio."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "location" {
  description = "Región del repositorio."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.location)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "repository_id" {
  description = "Nombre del repositorio."
  type        = string
  default     = "bnt-common-images"

  validation {
    condition     = can(regex("^bnt-[a-z0-9-]{1,58}$", var.repository_id))
    error_message = "repository_id debe empezar con 'bnt-' y usar minúsculas, dígitos y guiones."
  }
}

variable "kms_key" {
  description = "Llave KMS (salida kms_keys[...][\"ar\"] de 2-security) que cifra las imágenes. Debe estar en la misma región que el repositorio."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/${var.location}/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS en la misma región que el repositorio."
  }
}

variable "writers" {
  description = "Quién puede subir imágenes: alias => miembro IAM (normalmente la cuenta del pipeline de build). El alias es fijo para que el plan funcione aunque el email aún no se conozca."
  type        = map(string)
  default     = {}

  # Permisos solo a cuentas de servicio o grupos, nunca a personas ni al público.
  validation {
    condition     = alltrue([for m in values(var.writers) : can(regex("^(serviceAccount|group):[^@\\s]+@[^@\\s]+$", m))])
    error_message = "Los escritores deben ser serviceAccount:<email> o group:<email>; nunca user: ni allUsers."
  }
}

variable "readers" {
  description = "Quién puede bajar imágenes: alias => miembro IAM. Las cuentas con artifactregistry.reader a nivel de proyecto (los nodos de GKE) no necesitan estar aquí."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for m in values(var.readers) : can(regex("^(serviceAccount|group):[^@\\s]+@[^@\\s]+$", m))])
    error_message = "Los lectores deben ser serviceAccount:<email> o group:<email>; nunca user: ni allUsers."
  }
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
