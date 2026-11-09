variable "project_id" {
  description = "ID del proyecto donde se crean las zonas DNS (el de la VPC del entorno)."
  type        = string
}

variable "env" {
  description = "Entorno: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "network_id" {
  description = "ID de la VPC del entorno (projects/<p>/global/networks/<n>)."
  type        = string
}

variable "hub_network_id" {
  description = "ID de la VPC del hub. Se usa para que la oficina resuelva la zona del entorno y como destino del peering DNS. null = sin integración con el hub."
  type        = string
  default     = null
}

variable "private_zone_domain" {
  description = "Dominio de la zona privada del entorno, con punto final. null = <env>.gcp.bnt.internal."
  type        = string
  default     = null

  validation {
    condition     = var.private_zone_domain == null || can(regex("\\.$", var.private_zone_domain))
    error_message = "private_zone_domain debe terminar en punto (FQDN)."
  }
}

variable "googleapis_vip" {
  description = "VIP privada para las APIs de Google: 'restricted' (compatible con VPC-SC) o 'private'."
  type        = string
  default     = "restricted"

  validation {
    condition     = contains(["restricted", "private"], var.googleapis_vip)
    error_message = "googleapis_vip debe ser 'restricted' o 'private'."
  }
}

variable "onprem_dns_domain" {
  description = "Dominio DNS on-prem (con punto final). Si se define, se crea una zona de peering hacia el hub, que es quien reenvía a la oficina. null = sin zona de peering."
  type        = string
  default     = null

  validation {
    condition     = var.onprem_dns_domain == null || can(regex("\\.$", var.onprem_dns_domain))
    error_message = "onprem_dns_domain debe terminar en punto (FQDN), p. ej. 'banorte.onprem.'."
  }

  validation {
    condition     = var.onprem_dns_domain == null || var.hub_network_id != null
    error_message = "La zona de peering necesita hub_network_id."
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
