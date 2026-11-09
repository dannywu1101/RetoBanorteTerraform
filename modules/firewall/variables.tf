variable "project_id" {
  description = "ID del proyecto de la VPC a proteger."
  type        = string
}

variable "env" {
  description = "Entorno de la VPC: common (hub), dev, qa o prod. Se usa en los nombres."
  type        = string

  validation {
    condition     = contains(["common", "dev", "qa", "prod"], var.env)
    error_message = "env debe ser common, dev, qa o prod."
  }
}

variable "network_id" {
  description = "ID o self-link de la VPC a la que se asocia la política."
  type        = string
}

variable "internal_cidrs" {
  description = "Bloques del propio entorno; el tráfico entre ellos se permite."
  type        = list(string)

  validation {
    condition     = length(var.internal_cidrs) > 0 && alltrue([for c in var.internal_cidrs : can(cidrhost(c, 0))])
    error_message = "internal_cidrs debe tener al menos un CIDR IPv4 válido."
  }
}

variable "other_env_cidrs" {
  description = "Bloques de los demás entornos; su ingreso se niega de forma explícita (defensa en profundidad)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.other_env_cidrs : can(cidrhost(c, 0))])
    error_message = "other_env_cidrs debe contener CIDR IPv4 válidos."
  }
}

variable "onprem_cidrs" {
  description = "Bloques de las oficinas y el datacenter on-prem."
  type        = list(string)
  default     = ["192.168.0.0/16"]

  validation {
    condition     = alltrue([for c in var.onprem_cidrs : can(cidrhost(c, 0))])
    error_message = "onprem_cidrs debe contener CIDR IPv4 válidos."
  }
}

variable "onprem_allowed_ports" {
  description = "Protocolos y puertos que on-prem puede alcanzar. Vacío = on-prem no entra. Ejemplo: [{ protocol = \"tcp\", ports = [\"443\"] }]."
  type = list(object({
    protocol = string
    ports    = optional(list(string), [])
  }))
  default = []

  validation {
    condition     = alltrue([for p in var.onprem_allowed_ports : contains(["tcp", "udp", "icmp"], p.protocol)])
    error_message = "El protocolo debe ser tcp, udp o icmp. No se permite 'all' desde on-prem."
  }
}

variable "extra_ingress_rules" {
  description = "Reglas de ingreso adicionales (p. ej. balanceador -> app en el sprint 6). Llave = nombre de la regla."
  type = map(object({
    priority    = number
    action      = string
    description = string
    src_ranges  = list(string)
    layer4 = list(object({
      protocol = string
      ports    = optional(list(string), [])
    }))
  }))
  default = {}

  # Las prioridades base (500-3000) y la del deny-all quedan reservadas.
  validation {
    condition     = alltrue([for r in values(var.extra_ingress_rules) : r.priority >= 10000 && r.priority < 2000000000])
    error_message = "Las reglas adicionales deben usar prioridades entre 10000 y 1999999999."
  }

  validation {
    condition     = alltrue([for r in values(var.extra_ingress_rules) : contains(["allow", "deny"], r.action)])
    error_message = "action debe ser allow o deny."
  }
}

variable "use_hierarchical_policy" {
  description = "true = política jerárquica en la carpeta (requiere permisos de organización). false = política de red en la VPC."
  type        = bool
  default     = false
}

variable "folder_id" {
  description = "Carpeta donde se aplica la política jerárquica, con formato folders/<número>. Obligatoria si use_hierarchical_policy = true."
  type        = string
  default     = null

  validation {
    condition     = var.folder_id == null || can(regex("^folders/[0-9]+$", var.folder_id))
    error_message = "folder_id debe tener el formato folders/<número>."
  }

  validation {
    condition     = !var.use_hierarchical_policy || var.folder_id != null
    error_message = "folder_id es obligatorio cuando use_hierarchical_policy = true."
  }
}

variable "enable_logging" {
  description = "Activa el registro de cada regla (requisito del diseño)."
  type        = bool
  default     = true
}
