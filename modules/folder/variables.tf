variable "parent" {
  description = "Padre de las carpetas: organizations/<n> o folders/<n>. TODO: el ID real de la organización depende de la decisión pendiente 3 (CLAUDE.md, sección 7)."
  type        = string

  validation {
    condition     = can(regex("^(organizations|folders)/[0-9]+$", var.parent))
    error_message = "parent debe tener la forma organizations/<número> o folders/<número>."
  }
}

variable "folders" {
  description = "Carpetas a crear: clave (estable, p. ej. dev) => nombre visible."
  type        = map(string)

  validation {
    condition     = length(var.folders) >= 1
    error_message = "folders debe tener al menos una carpeta."
  }

  validation {
    condition     = alltrue([for n in values(var.folders) : can(regex("^[a-z][a-z0-9-]{2,29}$", n))])
    error_message = "Cada nombre de carpeta debe empezar con letra minúscula y tener de 3 a 30 caracteres: minúsculas, números y guiones."
  }
}

variable "deletion_protection" {
  description = "Si es true, Terraform no borra las carpetas (hay que desactivarlo antes de destruir)."
  type        = bool
  default     = true
}
