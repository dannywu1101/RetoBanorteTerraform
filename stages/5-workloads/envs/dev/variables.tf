variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se leen 3-networks y 2-security."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

variable "sql_tier" {
  description = "Tamaño de Cloud SQL. dev usa la máquina compartida más chica (barata, sin HA)."
  type        = string
  default     = "db-f1-micro"
}

variable "deletion_protection" {
  description = "Protección contra borrado del clúster y de la base. false en dev para poder apagar el sandbox."
  type        = bool
  default     = false
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "workloads"
}

variable "owner" {
  description = "Etiqueta owner."
  type        = string
  default     = "gcp-desarrolladores"
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo."
  }
}
