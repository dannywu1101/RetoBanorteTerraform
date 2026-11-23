variable "project_id" {
  description = "Proyecto donde viven las llaves y los secretos. En sandbox es el proyecto de pruebas; en landing zone serían proyectos de seguridad por entorno. Esta etapa no crea proyectos."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "security"
}

variable "owner" {
  description = "Etiqueta owner."
  type        = string
  default     = "gcp-seguridad-admins"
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

# La cuenta del pipeline de build (bnt-common-build) ya firma siempre
# (registry.tf); esto es para firmantes adicionales.
variable "image_signers" {
  description = "Firmantes adicionales de imágenes para Binary Authorization: alias => serviceAccount:<email> o group:<email>."
  type        = map(string)
  default     = {}
}
