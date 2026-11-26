# Variables de la conectividad híbrida (HA VPN) y de la simulación on-prem.
# Hay tres modos y por defecto no se crea ninguna VPN:
#   - ninguno:    enable_onprem_simulation = false y onprem_vpn_peer_ips = []
#   - simulación: enable_onprem_simulation = true
#   - real:       onprem_vpn_peer_ips con las IPs de la oficina + vpn_shared_secret_id

variable "enable_onprem_simulation" {
  description = "Crea una VPC bnt-sim-onprem-vpc (192.168.0.0/16) con su propia HA VPN contra el hub, para probar sin la oficina real. Cobra por hora por cada túnel."
  type        = bool
  default     = true # TEMPORAL: prueba de la oficina simulada (27 nov 2026); lo apaga el PR siguiente
}

# TODO(Banorte): IPs públicas del equipo VPN de la oficina.
variable "onprem_vpn_peer_ips" {
  description = "IPs públicas (1 o 2) del equipo VPN de la oficina. Vacío = sin VPN real."
  type        = list(string)
  default     = []

  validation {
    condition     = !(var.enable_onprem_simulation && length(var.onprem_vpn_peer_ips) > 0)
    error_message = "Elige un solo modo: simulación (enable_onprem_simulation) o VPN real (onprem_vpn_peer_ips), no los dos."
  }
}

# TODO(Banorte): ASN real del equipo de la oficina; 65001 es un placeholder.
variable "onprem_asn" {
  description = "ASN privado del lado on-prem (o de la VPC simulada)."
  type        = number
  default     = 65001
}

variable "vpn_tunnel_ranges" {
  description = "Rangos /30 link-local de los dos túneles; la oficina debe configurar los mismos."
  type        = list(string)
  default     = ["169.254.0.0/30", "169.254.1.0/30"]
}

# El secreto lo crea 2-security (salida vpn_psk_secret_id); su valor lo carga una
# persona (docs/runbooks/cargar-secreto-vpn.md).
variable "vpn_shared_secret_id" {
  description = "ID del secreto en Secret Manager con la clave IKE de la VPN real (p. ej. projects/<p>/secrets/<s>). Obligatorio con onprem_vpn_peer_ips."
  type        = string
  default     = null

  validation {
    condition     = length(var.onprem_vpn_peer_ips) == 0 || var.vpn_shared_secret_id != null
    error_message = "La VPN real necesita vpn_shared_secret_id: el secreto se lee de Secret Manager, nunca de tfvars."
  }
}

variable "sim_subnet_cidr" {
  description = "Subred de la VPC simulada. Debe caer dentro de 192.168.0.0/16 e incluir la IP del DNS simulado (192.168.0.53)."
  type        = string
  default     = "192.168.0.0/24"

  validation {
    condition     = try(cidrhost("${cidrhost(var.sim_subnet_cidr, 0)}/16", 0) == "192.168.0.0" && tonumber(split("/", var.sim_subnet_cidr)[1]) >= 16, false)
    error_message = "sim_subnet_cidr debe estar dentro de 192.168.0.0/16."
  }
}

# --- Hosts de la oficina simulada (onprem-sim-hosts.tf) ---

variable "state_bucket" {
  description = "Bucket de estado remoto (0-bootstrap). Solo se lee con enable_onprem_simulation = true, para tomar la llave de dev y la cuenta de apply."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_onprem_simulation || var.state_bucket != null
    error_message = "Con enable_onprem_simulation = true hace falta state_bucket: las VMs de la oficina simulada leen la llave KMS de 2-security y la cuenta de apply de 0-bootstrap."
  }
}

variable "sim_dns_domain" {
  description = "Zona que sirve el DNS simulado (192.168.0.53), con punto final. Con la simulación encendida y sin onprem_dns_domain, el hub la reenvía a ese servidor."
  type        = string
  default     = "oficina.bnt.internal."

  validation {
    condition     = can(regex("^([a-z0-9-]+\\.)+$", var.sim_dns_domain))
    error_message = "sim_dns_domain debe ser un FQDN en minúsculas que termine en punto, p. ej. 'oficina.bnt.internal.'."
  }
}

variable "sim_machine_type" {
  description = "Tipo de máquina de las VMs de la oficina simulada (DNS y host de prueba). Cada una cuenta contra la cuota de CPU del sandbox."
  type        = string
  default     = "e2-micro"
}
