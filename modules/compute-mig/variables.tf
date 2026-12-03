variable "project_id" {
  description = "Proyecto donde se crea el grupo."
  type        = string
}

variable "name" {
  description = "Nombre base del grupo de instancias."
  type        = string

  validation {
    condition     = can(regex("^bnt-[a-z0-9-]{1,43}[a-z0-9]$", var.name))
    error_message = "name debe seguir la convención bnt-<entorno>-<dominio>-<recurso>."
  }
}

variable "region" {
  description = "Región del grupo, de la subred y de la llave."
  type        = string
}

variable "subnetwork" {
  description = "ID o self-link de la subred privada."
  type        = string
}

variable "source_image" {
  description = "ID de la imagen endurecida e inmutable que ya sirve GET /healthz en el puerto 8080."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/images/[a-z][a-z0-9-]*$", var.source_image))
    error_message = "source_image debe apuntar a una imagen específica, sin alias de familia."
  }
}

variable "kms_key" {
  description = "ID de la llave regional CMEK con acceso del agente de Compute Engine."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/${var.region}/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe apuntar a una llave de la misma región que el grupo."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias del proyecto."
  type        = map(string)

  validation {
    condition     = alltrue([for key in ["env", "app", "owner", "cost_center", "managed_by"] : trimspace(lookup(var.labels, key, "")) != ""]) && lookup(var.labels, "managed_by", "") == "terraform"
    error_message = "labels debe incluir env, app, owner, cost_center y managed_by=terraform."
  }
}
