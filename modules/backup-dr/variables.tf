variable "project_id" {
  description = "Proyecto de la instancia de Cloud SQL. La bóveda, el plan y la asociación se crean en este mismo proyecto."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "env" {
  description = "Entorno (dev, qa o prod). Forma parte del nombre de la bóveda, el plan y la asociación: bnt-<entorno>-<función>."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "region" {
  description = "Región de la instancia primaria. La bóveda, el plan y la asociación deben estar en la misma región que la instancia."
  type        = string

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "instance_id" {
  description = "Nombre de la instancia PRIMARIA de Cloud SQL (salida instance_name del módulo cloud-sql), no la ruta completa. No puede ser una réplica: Backup and DR no asocia réplicas."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,96}[a-z0-9]$", var.instance_id))
    error_message = "instance_id debe ser el nombre de la instancia (minúsculas, dígitos y guiones; empieza con letra), no la ruta projects/…/instances/…."
  }
}

variable "retention_days" {
  description = "Días que se conserva cada respaldo diario (30 días según CLAUDE.md, sección 3.6). No puede ser menor que vault_min_retention_days."
  type        = number
  default     = 30

  validation {
    condition     = var.retention_days >= 1 && var.retention_days >= var.vault_min_retention_days
    error_message = "retention_days debe ser al menos 1 y no menor que vault_min_retention_days."
  }
}

# TODO(equipo): elegir la hora. Cloud SQL usa hoy 08:00 UTC (02:00 en Ciudad de
# México) en modules/cloud-sql; no se copia aquí porque aún no se decidió.
variable "backup_start_hour" {
  description = "Hora UTC (0 a 23) en que empieza la ventana diaria de respaldo. Sin valor por defecto: hay que decidirla."
  type        = number

  validation {
    condition     = var.backup_start_hour >= 0 && var.backup_start_hour <= 23 && floor(var.backup_start_hour) == var.backup_start_hour
    error_message = "backup_start_hour debe ser un entero entre 0 y 23."
  }
}

variable "pitr_log_retention_days" {
  description = "Días que se guardan los registros de transacciones para la recuperación a un punto en el tiempo (PITR). En Backup and DR lo gobierna el plan, no la instancia. No puede superar retention_days."
  type        = number
  default     = 7

  validation {
    condition     = var.pitr_log_retention_days >= 1 && var.pitr_log_retention_days <= var.retention_days
    error_message = "pitr_log_retention_days debe ser al menos 1 y no mayor que retention_days."
  }
}

variable "vault_min_retention_days" {
  description = "Retención mínima obligatoria de la bóveda, en días. Ningún respaldo puede borrarse antes; también impide borrar la bóveda mientras tenga respaldos vigentes."
  type        = number
  default     = 1

  validation {
    condition     = var.vault_min_retention_days >= 1 && floor(var.vault_min_retention_days) == var.vault_min_retention_days
    error_message = "vault_min_retention_days debe ser un entero de al menos 1."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte. Se aplican a la bóveda; el plan y la asociación no admiten etiquetas."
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
