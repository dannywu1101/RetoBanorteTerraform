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

# Control CIS 2.3: retención con candado (Bucket Lock) en el bucket de logs.
# APAGADO por defecto y así debe quedarse hasta que alguien lo decida a
# conciencia, porque encenderlo es IRREVERSIBLE:
#   - el candado no se puede quitar ni acortar el plazo (solo alargarlo);
#   - ningún log se puede borrar ni sobrescribir antes de cumplir
#     log_retention_days;
#   - el bucket no se puede borrar mientras tenga objetos dentro del plazo. Como
#     llegan logs todos los días, el bucket queda permanente y
#     `terraform destroy` de esta raíz deja de poder terminar;
#   - volver a `false` después no lo deshace: Terraform planearía recrear el
#     bucket y ese borrado fallaría.
# Antes de encenderlo, log_retention_days debe ser el plazo definitivo.
variable "log_retention_locked" {
  description = "true = el bucket de logs lleva una política de retención de log_retention_days con candado (Bucket Lock, CIS 2.3). IRREVERSIBLE: el bucket queda permanente."
  type        = bool
  default     = false
}

variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo."
  }
}
