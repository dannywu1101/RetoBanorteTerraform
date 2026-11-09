variable "mode" {
  description = "Modo de despliegue: 'sandbox' (todo en un proyecto, sin Shared VPC) o 'landing_zone' (un proyecto por VPC, con Shared VPC)."
  type        = string
  default     = "sandbox"

  validation {
    condition     = contains(["sandbox", "landing_zone"], var.mode)
    error_message = "mode debe ser 'sandbox' o 'landing_zone'."
  }
}

variable "hub_project_id" {
  description = "ID del proyecto del hub. En landing zone es bnt-common-net-hub; en sandbox, el proyecto de pruebas. Esta etapa no crea proyectos."
  type        = string
}

variable "hub_cidr" {
  description = "Bloque completo reservado para el hub (Diagrama 2)."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.hub_cidr, 0))
    error_message = "hub_cidr debe ser un CIDR IPv4 válido."
  }
}

variable "hub_subnets" {
  description = "Subredes del hub (alias => región y CIDR). Deben caer dentro de hub_cidr."
  type = map(object({
    region = string
    cidr   = string
  }))
  default = {
    usc1 = { region = "us-central1", cidr = "10.0.0.0/24" }
    use4 = { region = "us-east4", cidr = "10.0.1.0/24" }
  }
}

# TODO(Banorte): plan de direccionamiento pendiente de confirmar con el área de
# redes de Banorte y con Guillermo. Ver docs/red/plan-ip.md.
variable "environment_cidrs" {
  description = "Bloque /16 de cada entorno. Es la fuente única: los spokes lo leen de aquí para validar solapamientos y el hub lo anunciará a on-prem."
  type        = map(string)
  default = {
    dev  = "10.10.0.0/16"
    qa   = "10.20.0.0/16"
    prod = "10.30.0.0/16"
  }

  validation {
    condition     = alltrue([for k in keys(var.environment_cidrs) : contains(["dev", "qa", "prod"], k)])
    error_message = "Los entornos válidos son dev, qa y prod."
  }

  validation {
    condition     = alltrue([for c in values(var.environment_cidrs) : can(cidrhost(c, 0))])
    error_message = "environment_cidrs debe contener CIDR IPv4 válidos."
  }
}

# TODO(Banorte): confirmar los bloques reales de oficinas y datacenter.
variable "onprem_cidrs" {
  description = "Bloques de las oficinas y el datacenter de Banorte (Diagrama 2)."
  type        = list(string)
  default     = ["192.168.0.0/16"]
}

# TODO(Banorte): dominio DNS interno real. Mientras sea null no se crea la zona de reenvío.
variable "onprem_dns_domain" {
  description = "Dominio DNS on-prem que se reenvía a la oficina, con punto final. null = sin zona de reenvío."
  type        = string
  default     = null
}

# TODO(Banorte): IPs reales de los servidores DNS de la oficina.
variable "onprem_dns_servers" {
  description = "IPs de los servidores DNS de la oficina."
  type        = list(string)
  default     = []
}

variable "router_asn" {
  description = "ASN privado del Cloud Router del hub."
  type        = number
  default     = 64514
}

variable "googleapis_vip" {
  description = "VIP privada para las APIs de Google: 'restricted' (compatible con VPC-SC) o 'private'."
  type        = string
  default     = "restricted"
}

variable "onprem_allowed_ports" {
  description = "Protocolos y puertos que la oficina puede alcanzar en el hub. Vacío = ninguno."
  type = list(object({
    protocol = string
    ports    = optional(list(string), [])
  }))
  default = []
}

# TODO(Banorte): requiere permisos de organización (pendiente 2 de CLAUDE.md).
variable "use_hierarchical_firewall" {
  description = "true = política de firewall jerárquica en la carpeta common. false = política de red en la VPC."
  type        = bool
  default     = false
}

variable "folder_id" {
  description = "Carpeta common (folders/<número>), salida de la etapa 1-org. Solo si use_hierarchical_firewall = true."
  type        = string
  default     = null
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "network"
}

variable "owner" {
  description = "Etiqueta owner: grupo dueño del hub."
  type        = string
  default     = "gcp-red-admins"
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string
}
