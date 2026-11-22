variable "project_id" {
  description = "Proyecto a observar (en sandbox, el único)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se lee la llave de 2-security."
  type        = string
}

# TODO(equipo): correo del equipo para las alertas. null = las alertas existen
# pero no avisan a nadie (se ven en la consola de Cloud Monitoring).
variable "notification_email" {
  description = "Correo que recibe las alertas. null = sin canal de notificación."
  type        = string
  default     = null

  validation {
    condition     = var.notification_email == null || can(regex("^[^@\\s]+@[^@\\s]+\\.[a-z]{2,}$", var.notification_email))
    error_message = "notification_email debe ser un correo válido."
  }
}

variable "log_retention_days" {
  description = "Días que se conservan los logs centralizados."
  type        = number
  default     = 30
}

variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo."
  }
}
