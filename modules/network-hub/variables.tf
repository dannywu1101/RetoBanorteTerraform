variable "project_id" {
  description = "ID del proyecto donde vive la VPC del hub (bnt-common-net-hub en modo landing zone)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido (6-30 caracteres, minúsculas, dígitos y guiones)."
  }
}

variable "name_prefix" {
  description = "Prefijo de nombres con el formato <empresa>-<entorno>-<dominio>-<recurso>."
  type        = string
  default     = "bnt-common-net-hub"

  validation {
    condition     = can(regex("^bnt-[a-z0-9]+(-[a-z0-9]+)+$", var.name_prefix))
    error_message = "name_prefix debe empezar con 'bnt-' y usar solo minúsculas, dígitos y guiones."
  }
}

variable "subnets" {
  description = "Subredes del hub. La llave es un alias corto de la región (p. ej. usc1) y se usa en el nombre."
  type = map(object({
    region = string
    cidr   = string
  }))

  validation {
    condition     = alltrue([for s in values(var.subnets) : can(cidrhost(s.cidr, 0))])
    error_message = "Todas las subredes deben tener un CIDR IPv4 válido."
  }

  validation {
    condition     = alltrue([for s in values(var.subnets) : contains(["us-central1", "us-east4"], s.region)])
    error_message = "Solo se permiten las regiones us-central1 y us-east4 (política de organización)."
  }

  # RFC1918: el bloque, recortado al prefijo de 10/8, 172.16/12 o 192.168/16,
  # debe caer dentro de alguno de ellos. El no solapamiento se verifica en cidr.tf.
  validation {
    condition = alltrue([
      for s in values(var.subnets) : anytrue([
        for r in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"] : try(
          tonumber(split("/", s.cidr)[1]) >= tonumber(split("/", r)[1]) &&
          cidrhost("${cidrhost(s.cidr, 0)}/${split("/", r)[1]}", 0) == cidrhost(r, 0),
          false
        )
      ])
    ])
    error_message = "Todas las subredes deben usar rangos privados RFC1918 (10/8, 172.16/12 o 192.168/16)."
  }
}

variable "onprem_cidrs" {
  description = "Bloques de las oficinas y el datacenter on-prem. Solo se usan para validar que el hub no se solape con ellos."
  type        = list(string)
  default     = ["192.168.0.0/16"]

  validation {
    condition     = alltrue([for c in var.onprem_cidrs : can(cidrhost(c, 0))])
    error_message = "onprem_cidrs debe contener CIDR IPv4 válidos."
  }
}

variable "router_region" {
  description = "Región del Cloud Router que terminará los túneles de la HA VPN."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.router_region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "router_asn" {
  description = "ASN privado del Cloud Router del hub (lado GCP de la sesión BGP)."
  type        = number
  default     = 64514

  validation {
    condition     = (var.router_asn >= 64512 && var.router_asn <= 65534) || (var.router_asn >= 4200000000 && var.router_asn <= 4294967294)
    error_message = "router_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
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
  description = "Dominio DNS on-prem que se reenvía a la oficina (con punto final, p. ej. 'banorte.onprem.'). null = no se crea la zona de reenvío."
  type        = string
  default     = null

  validation {
    condition     = var.onprem_dns_domain == null || can(regex("\\.$", var.onprem_dns_domain))
    error_message = "onprem_dns_domain debe terminar en punto (FQDN), p. ej. 'banorte.onprem.'."
  }
}

variable "onprem_dns_servers" {
  description = "IPs de los servidores DNS de la oficina, destino de la zona de reenvío."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for ip in var.onprem_dns_servers : can(cidrhost("${ip}/32", 0))])
    error_message = "onprem_dns_servers debe contener direcciones IPv4 válidas."
  }

  validation {
    condition     = var.onprem_dns_domain == null || length(var.onprem_dns_servers) > 0
    error_message = "Si se define onprem_dns_domain hace falta al menos un servidor en onprem_dns_servers."
  }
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
