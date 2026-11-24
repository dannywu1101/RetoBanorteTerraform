variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se leen 1-org, 0-bootstrap y 3-networks."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

# TODO(Banorte): cuenta de facturación real (CLAUDE.md, sección 7, punto 3);
# no se asume un valor.
variable "billing_account" {
  description = "Cuenta de facturación de los proyectos, con el formato XXXXXX-XXXXXX-XXXXXX. TODO: valor real pendiente."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
  }
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center. TODO: valor real pendiente."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo (regla de etiquetas de GCP)."
  }
}

# El ID sale de la convención bnt-<folder_key>-<function>-<nn>. Quitar una
# entrada no recrea las demás (for_each), pero el proyecto no se borra solo:
# el módulo project usa deletion_policy = PREVENT.
variable "projects" {
  description = "Proyectos de servicio: alias => entorno (folder_key: dev, qa o prod), función y consecutivo del ID, y si se adjunta a la Shared VPC de 3-networks/<entorno>."
  type = map(object({
    folder_key        = string
    function          = optional(string, "app")
    sequence          = optional(number, 1)
    attach_shared_vpc = optional(bool, true)
  }))
  default = {
    dev  = { folder_key = "dev" }
    qa   = { folder_key = "qa" }
    prod = { folder_key = "prod" }
  }

  validation {
    condition     = length(var.projects) >= 1
    error_message = "projects debe incluir al menos un proyecto."
  }

  validation {
    condition     = alltrue([for p in values(var.projects) : contains(["dev", "qa", "prod"], p.folder_key)])
    error_message = "folder_key debe ser dev, qa o prod: esta etapa solo crea proyectos de servicio de los entornos."
  }
}

# Unión de stages/0-bootstrap/apis.tf y stages/2-security/apis.tf, sin agregar
# ninguna. Nombres sin confirmar contra GCP en un proyecto nuevo.
variable "apis" {
  description = "APIs que se habilitan en cada proyecto: la unión de las que hoy habilitan 0-bootstrap y 2-security."
  type        = set(string)
  default = [
    # 0-bootstrap
    "cloudkms.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "dns.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "secretmanager.googleapis.com",
    "servicenetworking.googleapis.com",
    "serviceusage.googleapis.com",
    "storage.googleapis.com",
    "sts.googleapis.com",
    # 2-security
    "container.googleapis.com",
    "sqladmin.googleapis.com",
    "binaryauthorization.googleapis.com",
    "containeranalysis.googleapis.com",
    "artifactregistry.googleapis.com",
    "gkehub.googleapis.com",
    "anthosconfigmanagement.googleapis.com",
    "cloudasset.googleapis.com",
    "redis.googleapis.com",
    "run.googleapis.com",
  ]
}

variable "vpc_sc_enabled" {
  description = "Crea el perímetro de VPC Service Controls alrededor de los proyectos de prod. false = sin perímetro."
  type        = bool
  default     = true
}

variable "vpc_sc_dry_run" {
  description = "true = el perímetro solo audita (registra lo que bloquearía). false = bloquea; es una decisión aparte, tras revisar los registros."
  type        = bool
  default     = true
}

variable "access_policy_id" {
  description = "ID numérico de una política de acceso ya existente en la organización. null = la crea el módulo vpc-sc (solo puede haber una por organización)."
  type        = string
  default     = null
}
