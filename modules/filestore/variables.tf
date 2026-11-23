variable "project_id" {
  description = "Proyecto de la instancia (en sandbox, el mismo de la red)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "name" {
  description = "Nombre de la instancia. Convención: bnt-<entorno>-app-<función>."
  type        = string

  validation {
    condition     = can(regex("^bnt-[a-z0-9][a-z0-9-]{1,57}[a-z0-9]$", var.name))
    error_message = "El nombre debe empezar con 'bnt-' y usar 6-63 caracteres en minúsculas, dígitos y guiones."
  }
}

variable "tier" {
  description = "Nivel de servicio. ZONAL (1 TiB mínimo, el más barato que se permite), REGIONAL o ENTERPRISE. Los niveles BASIC_* quedan fuera porque se asume que no admiten CMEK."
  type        = string
  default     = "ZONAL"

  # OJO: que los niveles BASIC_* no admitan CMEK NO se confirmó contra la
  # documentación de Filestore. Si algún BASIC la admite, podría ser más barato.
  validation {
    condition     = contains(["ZONAL", "REGIONAL", "ENTERPRISE"], var.tier)
    error_message = "tier debe ser ZONAL, REGIONAL o ENTERPRISE (los niveles BASIC_* se excluyen porque se asume que no admiten CMEK)."
  }
}

# Una zona (us-central1-a) para ZONAL y una región (us-east4) para los demás
# niveles. El esquema del proveedor documenta la región solo para ENTERPRISE;
# que REGIONAL también la acepte no se confirmó.
variable "location" {
  description = "Zona (nivel ZONAL, p. ej. us-central1-a) o región (REGIONAL y ENTERPRISE, p. ej. us-east4). Solo us-central1 y us-east4. Debe coincidir con la región de la llave KMS."
  type        = string
  default     = "us-central1-a"

  validation {
    condition = (var.tier == "ZONAL"
      ? can(regex("^(us-central1|us-east4)-[a-f]$", var.location))
    : can(regex("^(us-central1|us-east4)$", var.location)))
    error_message = "Solo se permiten us-central1 y us-east4: con tier ZONAL va una zona (us-central1-a) y con REGIONAL o ENTERPRISE una región (us-east4)."
  }
}

variable "capacity_gb" {
  description = "Capacidad del recurso compartido en GiB. Mínimo 1024 (1 TiB); el costo es alto y no se puede reducir sin recrear la instancia."
  type        = number
  default     = 1024

  # El paso de 256 GiB entre 1 y 10 TiB no se confirmó contra la documentación.
  validation {
    condition     = var.capacity_gb >= 1024 && var.capacity_gb <= 10240 && (var.capacity_gb - 1024) % 256 == 0
    error_message = "capacity_gb debe estar entre 1024 y 10240 y crecer en pasos de 256 (1024, 1280, 1536, ...)."
  }
}

variable "file_share_name" {
  description = "Nombre del recurso compartido NFS (hasta 16 caracteres)."
  type        = string
  default     = "share"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,15}$", var.file_share_name))
    error_message = "file_share_name debe empezar con una letra minúscula y tener hasta 16 caracteres entre minúsculas, dígitos y guion bajo."
  }
}

variable "network_id" {
  description = "ID completo de la VPC del entorno (salida network_id de 3-networks). La instancia solo tendrá IP privada en esta red."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe ser el ID completo de la VPC: projects/<proyecto>/global/networks/<nombre>."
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

variable "kms_key" {
  description = "Llave KMS de la instancia, en la misma región que location. TODO: 2-security todavía no tiene llave ni permiso para Filestore."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }

  validation {
    condition     = try(split("/", var.kms_key)[3] == regex("^[a-z]+-[a-z0-9]+", var.location), false)
    error_message = "La llave KMS debe estar en la misma región que la instancia (location)."
  }
}

variable "nfs_ip_ranges" {
  description = "Rangos CIDR privados que pueden montar el NFS. Filestore controla el acceso por IP, no por IAM."
  type        = list(string)

  validation {
    condition     = length(var.nfs_ip_ranges) > 0
    error_message = "nfs_ip_ranges no puede estar vacía: sin rangos nadie podría montar el recurso compartido."
  }

  validation {
    condition = alltrue([
      for r in var.nfs_ip_ranges :
      can(cidrhost(r, 0)) && can(regex("^(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", r))
    ])
    error_message = "Cada rango debe ser un CIDR privado (10.0.0.0/8, 172.16.0.0/12 o 192.168.0.0/16); nada de 0.0.0.0/0."
  }
}

variable "access_mode" {
  description = "Acceso de los clientes al recurso compartido: READ_WRITE o READ_ONLY."
  type        = string
  default     = "READ_WRITE"

  validation {
    condition     = contains(["READ_WRITE", "READ_ONLY"], var.access_mode)
    error_message = "access_mode debe ser READ_WRITE o READ_ONLY."
  }
}

variable "squash_mode" {
  description = "ROOT_SQUASH (el root del cliente pierde privilegios, recomendado) o NO_ROOT_SQUASH."
  type        = string
  default     = "ROOT_SQUASH"

  validation {
    condition     = contains(["ROOT_SQUASH", "NO_ROOT_SQUASH"], var.squash_mode)
    error_message = "squash_mode debe ser ROOT_SQUASH o NO_ROOT_SQUASH."
  }
}

variable "deletion_protection" {
  description = "Protege la instancia contra borrado. Solo se apaga en dev del sandbox para poder destruirla; nunca en prod."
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
