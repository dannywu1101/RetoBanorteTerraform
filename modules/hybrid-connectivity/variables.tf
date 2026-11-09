variable "project_id" {
  description = "ID del proyecto donde viven la VPC y el Cloud Router de este lado de la VPN."
  type        = string
}

variable "name_prefix" {
  description = "Prefijo de nombres con el formato <empresa>-<entorno>-<dominio>, p. ej. bnt-common-net-hub."
  type        = string

  validation {
    condition     = can(regex("^bnt-[a-z0-9]+(-[a-z0-9]+)+$", var.name_prefix))
    error_message = "name_prefix debe empezar con 'bnt-' y usar solo minúsculas, dígitos y guiones."
  }
}

variable "region" {
  description = "Región de la VPN. Debe ser la misma del Cloud Router."
  type        = string

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "network_self_link" {
  description = "Self-link de la VPC donde se crea el HA VPN gateway."
  type        = string
}

variable "router_name" {
  description = "Nombre del Cloud Router existente donde se cuelgan las interfaces y sesiones BGP (no se crea aquí)."
  type        = string
}

variable "peer" {
  description = "Otro extremo de la VPN. gcp_gateway = self-link de un HA VPN gateway de GCP (simulación). external_ips = 1 o 2 IPs públicas del equipo de la oficina (VPN real). Se define solo uno."
  type = object({
    gcp_gateway  = optional(string)
    external_ips = optional(list(string), [])
  })

  validation {
    condition     = (var.peer.gcp_gateway != null) != (length(var.peer.external_ips) > 0)
    error_message = "Define exactamente uno: peer.gcp_gateway o peer.external_ips."
  }

  validation {
    condition     = length(var.peer.external_ips) <= 2 && alltrue([for ip in var.peer.external_ips : can(cidrhost("${ip}/32", 0))])
    error_message = "peer.external_ips admite 1 o 2 direcciones IPv4 válidas."
  }
}

variable "peer_asn" {
  description = "ASN privado del otro extremo de la sesión BGP."
  type        = number

  validation {
    condition     = (var.peer_asn >= 64512 && var.peer_asn <= 65534) || (var.peer_asn >= 4200000000 && var.peer_asn <= 4294967294)
    error_message = "peer_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
}

variable "tunnel_ranges" {
  description = "Dos rangos /30 link-local, uno por túnel. Los dos extremos deben usar los mismos."
  type        = list(string)
  default     = ["169.254.0.0/30", "169.254.1.0/30"]

  # HA VPN da 99.99 % de SLA solo con dos túneles, uno por interfaz del gateway.
  validation {
    condition     = length(var.tunnel_ranges) == 2 && length(distinct(var.tunnel_ranges)) == 2
    error_message = "Se requieren exactamente 2 rangos distintos (uno por túnel)."
  }

  validation {
    condition = alltrue([
      for r in var.tunnel_ranges : try(
        split("/", r)[1] == "30" && cidrhost("${cidrhost(r, 0)}/16", 0) == "169.254.0.0",
        false
      )
    ])
    error_message = "Cada rango debe ser un /30 dentro de 169.254.0.0/16."
  }
}

variable "bgp_host_index" {
  description = "Qué IP del /30 toma este lado: 1 o 2. El otro extremo usa la otra; así nunca chocan."
  type        = number
  default     = 1

  validation {
    condition     = contains([1, 2], var.bgp_host_index)
    error_message = "bgp_host_index debe ser 1 o 2."
  }
}

variable "shared_secret" {
  description = "Secreto compartido IKE de los túneles. Se lee de Secret Manager (o random_password en la simulación); nunca va en tfvars."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.shared_secret) >= 20
    error_message = "El secreto compartido debe tener al menos 20 caracteres."
  }
}

variable "advertise_mode" {
  description = "DEFAULT = anuncia solo las subredes de esta VPC. CUSTOM = anuncia advertised_ip_ranges además de las subredes."
  type        = string
  default     = "CUSTOM"

  validation {
    condition     = contains(["DEFAULT", "CUSTOM"], var.advertise_mode)
    error_message = "advertise_mode debe ser DEFAULT o CUSTOM."
  }
}

variable "advertised_ip_ranges" {
  description = "Rangos extra que se anuncian por BGP en modo CUSTOM (p. ej. los /16 de los spokes y 35.199.192.0/19)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for r in var.advertised_ip_ranges : can(cidrhost(r, 0))])
    error_message = "advertised_ip_ranges debe contener CIDR IPv4 válidos."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte (se aplican al gateway y a los túneles)."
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
