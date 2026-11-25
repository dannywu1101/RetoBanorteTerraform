variable "project_id" {
  description = "Proyecto de la instancia (en sandbox, el mismo de la red)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "env" {
  description = "Entorno: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

# GCP no deja reusar el nombre de una instancia borrada durante unos 7 días.
# El sufijo permite recrearla antes (simulacros y mediciones en el sandbox).
variable "name_suffix" {
  description = "Sufijo opcional del nombre de la instancia (bnt-<env>-app-sql-<sufijo>). Vacío = nombre de la convención."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([a-z0-9]{1,8})?$", var.name_suffix))
    error_message = "name_suffix admite hasta 8 minúsculas o dígitos, sin guiones."
  }
}

variable "region" {
  description = "Región de la instancia principal."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "network_id" {
  description = "ID de la VPC del entorno (salida network_id de 3-networks). La instancia solo tendrá IP privada en esta red."
  type        = string
}

variable "psa_connection" {
  description = "Nombre del peering de Private Service Access (salida psa_connection_peering de 3-networks). Garantiza que la conexión exista antes de crear la instancia."
  type        = string

  validation {
    condition     = length(var.psa_connection) > 0
    error_message = "psa_connection es obligatorio: sin Private Service Access la instancia no tendría IP privada."
  }
}

variable "kms_key" {
  description = "Llave KMS de la instancia principal (salida kms_keys[\"<env>-usc1\"][\"sql\"] de 2-security)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

variable "database_version" {
  description = "Versión de PostgreSQL."
  type        = string
  default     = "POSTGRES_18"

  validation {
    condition     = can(regex("^POSTGRES_[0-9]+$", var.database_version))
    error_message = "database_version debe ser una versión de PostgreSQL, p. ej. POSTGRES_18."
  }
}

variable "tier" {
  description = "Tamaño de la máquina. db-f1-micro para dev (barato, sin HA); db-custom-2-7680 o mayor para prod."
  type        = string
  default     = "db-f1-micro"
}

variable "high_availability" {
  description = "true = instancia REGIONAL con failover automático a otra zona (prod, 99.9 %). false = ZONAL (dev)."
  type        = bool
  default     = false

  validation {
    condition     = !(var.high_availability && contains(["db-f1-micro", "db-g1-small"], var.tier))
    error_message = "Alta disponibilidad requiere una máquina dedicada; db-f1-micro y db-g1-small no la soportan."
  }
}

variable "disk_size_gb" {
  description = "Tamaño inicial del disco en GB (crece solo)."
  type        = number
  default     = 10

  validation {
    condition     = var.disk_size_gb >= 10
    error_message = "El disco mínimo es de 10 GB."
  }
}

variable "backup_retention_count" {
  description = "Cuántos respaldos diarios se conservan. CLAUDE.md §3.6 pide 30 días."
  type        = number
  default     = 30

  validation {
    condition     = var.backup_retention_count >= 7 && var.backup_retention_count <= 365
    error_message = "Conserva entre 7 y 365 respaldos."
  }
}

# Backup and DR reemplaza los respaldos nativos (ADR 0023). Se apaga solo en la
# instancia que tenga una asociación del módulo backup-dr; la réplica nunca
# lleva respaldos.
variable "native_backups_enabled" {
  description = "true = respaldos nativos de Cloud SQL y PITR en la instancia principal. false = los hace Backup and DR (módulo backup-dr); apaga backup_configuration.enabled y point_in_time_recovery_enabled."
  type        = bool
  default     = true
  nullable    = false
}

variable "pitr_log_retention_days" {
  description = "Días de logs de transacciones para recuperar a cualquier minuto (PITR). Es lo que permite un RPO de minutos."
  type        = number
  default     = 7

  validation {
    condition     = var.pitr_log_retention_days >= 1 && var.pitr_log_retention_days <= 7
    error_message = "PITR admite entre 1 y 7 días de logs."
  }
}

variable "dr_replica" {
  description = "Réplica de lectura en otra región para recuperación ante desastres (prod). null = sin réplica."
  type = object({
    region  = string
    kms_key = string
    tier    = optional(string)
  })
  default = null

  validation {
    condition     = var.dr_replica == null || try(contains(["us-central1", "us-east4"], var.dr_replica.region), false)
    error_message = "La réplica solo puede estar en us-central1 o us-east4."
  }

  validation {
    condition     = var.dr_replica == null || try(var.dr_replica.region != var.region, false)
    error_message = "La réplica de DR debe estar en una región distinta a la principal."
  }
}

variable "databases" {
  description = "Bases de datos que se crean en la instancia."
  type        = list(string)
  default     = ["app"]
}

variable "iam_service_accounts" {
  description = "Cuentas de servicio que entran a la base con autenticación IAM (sin contraseña): alias fijo => email. El alias permite planear aunque el email aún no se conozca. Así no hay contraseñas en el código ni en el estado."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for e in values(var.iam_service_accounts) : can(regex("^[^@\\s]+@[^@\\s]+\\.iam\\.gserviceaccount\\.com$", e))])
    error_message = "iam_service_accounts debe contener emails de cuentas de servicio."
  }
}

variable "deletion_protection" {
  description = "Impide borrar la instancia. true en prod; false en dev para poder apagar el sandbox."
  type        = bool
  default     = true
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
