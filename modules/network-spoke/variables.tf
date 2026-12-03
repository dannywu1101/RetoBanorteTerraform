variable "project_id" {
  description = "ID del proyecto donde vive la VPC del spoke. En modo sandbox es el mismo proyecto que el hub."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido (6-30 caracteres, minúsculas, dígitos y guiones)."
  }
}

variable "env" {
  description = "Entorno del spoke: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "subnets" {
  description = "Subredes del spoke. La llave es un alias corto de la región (p. ej. usc1). secondary_ranges son los rangos alias para GKE (nombre => CIDR)."
  type = map(object({
    region           = string
    cidr             = string
    secondary_ranges = optional(map(string), {})
  }))

  validation {
    condition     = alltrue([for s in values(var.subnets) : contains(["us-central1", "us-east4"], s.region)])
    error_message = "Solo se permiten las regiones us-central1 y us-east4 (política de organización)."
  }

  # RFC1918 (y de paso CIDR válido): el bloque, recortado al prefijo de 10/8,
  # 172.16/12 o 192.168/16, debe caer dentro de alguno. Aplica a rangos primarios y secundarios.
  validation {
    condition = alltrue([
      for c in flatten([for s in values(var.subnets) : concat([s.cidr], values(s.secondary_ranges))]) : anytrue([
        for r in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"] : try(
          tonumber(split("/", c)[1]) >= tonumber(split("/", r)[1]) &&
          cidrhost("${cidrhost(c, 0)}/${split("/", r)[1]}", 0) == cidrhost(r, 0),
          false
        )
      ])
    ])
    error_message = "Los rangos primarios y secundarios deben ser CIDR válidos y privados RFC1918 (10/8, 172.16/12 o 192.168/16)."
  }
}

variable "proxy_only_subnets" {
  description = "Subredes proxy-only para los balanceadores internos L7 (propósito REGIONAL_MANAGED_PROXY). Llave = alias de región."
  type = map(object({
    region = string
    cidr   = string
  }))
  default = {}

  validation {
    condition     = alltrue([for s in values(var.proxy_only_subnets) : contains(["us-central1", "us-east4"], s.region)])
    error_message = "Solo se permiten las regiones us-central1 y us-east4 (política de organización)."
  }

  validation {
    condition = alltrue([
      for s in values(var.proxy_only_subnets) : anytrue([
        for r in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"] : try(
          tonumber(split("/", s.cidr)[1]) >= tonumber(split("/", r)[1]) &&
          cidrhost("${cidrhost(s.cidr, 0)}/${split("/", r)[1]}", 0) == cidrhost(r, 0),
          false
        )
      ])
    ])
    error_message = "Las subredes proxy-only deben ser CIDR válidos y privados RFC1918."
  }
}

variable "psa_cidr" {
  description = "Rango reservado para Private Service Access (Cloud SQL, Memorystore, Filestore). null = no se crea la conexión."
  type        = string
  default     = null

  validation {
    condition = var.psa_cidr == null || anytrue([
      for r in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"] : try(
        tonumber(split("/", var.psa_cidr)[1]) >= tonumber(split("/", r)[1]) &&
        cidrhost("${cidrhost(var.psa_cidr, 0)}/${split("/", r)[1]}", 0) == cidrhost(r, 0),
        false
      )
    ])
    error_message = "psa_cidr debe ser un CIDR válido y privado RFC1918."
  }
}

variable "hub_network_self_link" {
  description = "Self-link de la VPC del hub (salida network_self_link del módulo network-hub)."
  type        = string
}

variable "hub_network_name" {
  description = "Nombre de la VPC del hub; se usa para nombrar el peering del lado hub."
  type        = string
}

variable "hub_cidr" {
  description = "Bloque del hub. Solo se usa para validar que el spoke no se solape con él."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.hub_cidr, 0))
    error_message = "hub_cidr debe ser un CIDR IPv4 válido."
  }
}

variable "onprem_cidrs" {
  description = "Bloques de las oficinas y el datacenter on-prem. Solo se usan para validar que no haya solapamiento."
  type        = list(string)
  default     = ["192.168.0.0/16"]

  validation {
    condition     = alltrue([for c in var.onprem_cidrs : can(cidrhost(c, 0))])
    error_message = "onprem_cidrs debe contener CIDR IPv4 válidos."
  }
}

variable "other_env_cidrs" {
  description = "Bloques /16 de los demás entornos. Solo se usan para validar que no haya solapamiento."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.other_env_cidrs : can(cidrhost(c, 0))])
    error_message = "other_env_cidrs debe contener CIDR IPv4 válidos."
  }
}

variable "enable_shared_vpc_host" {
  description = "Convierte el proyecto en host de Shared VPC. Solo en modo landing zone: en sandbox hub y spokes comparten proyecto."
  type        = bool
  default     = false
}

variable "enable_dns_logging" {
  description = "Crea una política de DNS que registra las consultas de la VPC del spoke (control CIS 2.12). Apagarlo deja al spoke sin logs de DNS."
  type        = bool
  default     = true
}

variable "flow_log_sampling" {
  description = "Fracción de flujos que se registran en VPC Flow Logs. 1.0 (todos) cumple el control CIS 3.8; se puede bajar hasta 0.5, el mínimo de la especificación de Banorte, y entonces el control deja de cumplirse."
  type        = number
  default     = 1.0

  validation {
    condition     = var.flow_log_sampling >= 0.5 && var.flow_log_sampling <= 1
    error_message = "flow_log_sampling debe estar entre 0.5 y 1."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte. Se aplican a los recursos que las soportan."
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

variable "additional_psa_range_names" {
  description = "Nombres de rangos adicionales reservados para la conexión de Private Service Access."
  type        = list(string)
  default     = []
}
