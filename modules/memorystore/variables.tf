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

# GCP no deja reusar el nombre de una instancia borrada de inmediato.
# El sufijo permite recrearla antes (simulacros y mediciones en el sandbox).
variable "name_suffix" {
  description = "Sufijo opcional del nombre de la instancia (bnt-<env>-app-redis-<sufijo>). Vacío = nombre de la convención."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([a-z0-9]{1,8})?$", var.name_suffix))
    error_message = "name_suffix admite hasta 8 minúsculas o dígitos, sin guiones."
  }
}

variable "region" {
  description = "Región de la instancia."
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

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe tener la forma projects/<proyecto>/global/networks/<red>."
  }
}

variable "psa_connection" {
  description = "Nombre del peering de Private Service Access (salida psa_connection_peering de 3-networks). Garantiza que la conexión exista antes de crear la instancia."
  type        = string

  validation {
    condition     = length(var.psa_connection) > 0
    error_message = "psa_connection es obligatorio: sin Private Service Access la instancia no tendría IP privada."
  }
}

# 2-security crea la llave "redis" de cada entorno y le da permiso al agente de
# servicio de Memorystore sobre ella.
variable "kms_key" {
  description = "Llave KMS de la instancia, en la misma región que ella (salida kms_keys[\"<env>-usc1\"][\"redis\"] de 2-security)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }

  validation {
    condition     = !can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key)) || split("/", var.kms_key)[3] == var.region
    error_message = "La llave KMS debe estar en la misma región que la instancia."
  }
}

variable "redis_version" {
  description = "Versión de Redis (formato REDIS_<mayor>_<menor>). REDIS_7_2 comprobada en dev el 23 nov 2026."
  type        = string
  default     = "REDIS_7_2"

  validation {
    condition     = can(regex("^REDIS_[0-9]+_[0-9]+$", var.redis_version))
    error_message = "redis_version debe tener el formato REDIS_<mayor>_<menor>, p. ej. REDIS_7_2."
  }
}

variable "memory_size_gb" {
  description = "Memoria de la instancia en GB. 1 GB para dev (barato)."
  type        = number
  default     = 1

  validation {
    condition     = var.memory_size_gb >= 1 && var.memory_size_gb <= 300 && var.memory_size_gb == floor(var.memory_size_gb)
    error_message = "memory_size_gb debe ser un entero entre 1 y 300."
  }
}

variable "high_availability" {
  description = "true = STANDARD_HA, con réplica en otra zona y failover automático (prod). false = BASIC, instancia única (dev)."
  type        = bool
  default     = false
}

variable "auth_enabled" {
  description = "Activa AUTH (contraseña). La contraseña generada queda en el estado de Terraform y el módulo no la expone (ADR 0017)."
  type        = bool
  default     = true
}

# ADR 0017, sección "Contraseña para la aplicación": con esta llave el módulo
# copia la contraseña de AUTH a un secreto de Secret Manager cifrado con CMEK,
# para que la aplicación la lea con su propia identidad. null = no se crea.
variable "auth_secret_kms_key" {
  description = "Llave KMS del secreto con la contraseña de AUTH, en la región de la instancia (salida kms_keys[\"<env>-usc1\"][\"secrets\"] de 2-security). null = no se crea el secreto."
  type        = string
  default     = null

  validation {
    condition     = var.auth_secret_kms_key == null || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.auth_secret_kms_key))
    error_message = "auth_secret_kms_key debe ser el ID completo de una llave de Cloud KMS."
  }

  # La réplica del secreto vive en la región de la instancia y la llave debe
  # estar en esa misma región.
  validation {
    condition     = var.auth_secret_kms_key == null || !can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.auth_secret_kms_key)) || split("/", coalesce(var.auth_secret_kms_key, "x/x/x/x"))[3] == var.region
    error_message = "La llave del secreto debe estar en la misma región que la instancia."
  }

  validation {
    condition     = var.auth_secret_kms_key == null || var.auth_enabled
    error_message = "Sin AUTH (auth_enabled = false) no hay contraseña que copiar a Secret Manager."
  }
}

variable "auth_secret_accessors" {
  # Mapa con alias fijo (p. ej. app) para que el plan funcione aunque el correo
  # de la cuenta no se conozca hasta crearla (igual que iam_service_accounts de
  # cloud-sql).
  description = "Cuentas de servicio que pueden leer el secreto con la contraseña, como alias => \"serviceAccount:<correo>\". Reciben roles/secretmanager.secretAccessor solo sobre ese secreto."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for m in values(var.auth_secret_accessors) : startswith(m, "serviceAccount:")])
    error_message = "auth_secret_accessors solo admite cuentas de servicio (serviceAccount:<correo>): los permisos van a identidades de cargas, nunca a personas."
  }
}

variable "maintenance_window" {
  description = "Ventana semanal de mantenimiento (hora en UTC). Por defecto, domingo 09:00 UTC (03:00 en Ciudad de México), igual que cloud-sql."
  type = object({
    day  = string
    hour = number
  })
  default = {
    day  = "SUNDAY"
    hour = 9
  }

  validation {
    condition     = contains(["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"], var.maintenance_window.day)
    error_message = "maintenance_window.day debe ser un día en inglés y mayúsculas, de MONDAY a SUNDAY."
  }

  validation {
    condition     = var.maintenance_window.hour >= 0 && var.maintenance_window.hour <= 23 && var.maintenance_window.hour == floor(var.maintenance_window.hour)
    error_message = "maintenance_window.hour debe ser un entero entre 0 y 23."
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
