# Ejemplo mínimo: lado hub de una VPN real hacia la oficina.
# Las IPs del peer son de documentación (RFC 5737), no de Banorte.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "vpn_shared_secret" {
  description = "Secreto IKE; en las raíces reales se lee de Secret Manager."
  type        = string
  sensitive   = true
}

module "vpn_hub" {
  source = "../.."

  project_id        = "bnt-sandbox-ejemplo"
  name_prefix       = "bnt-common-net-hub"
  region            = "us-central1"
  network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-ejemplo/global/networks/bnt-common-net-hub-vpc"
  router_name       = "bnt-common-net-hub-vpn-cr"

  peer     = { external_ips = ["203.0.113.10", "203.0.113.11"] }
  peer_asn = 65001

  shared_secret = var.vpn_shared_secret

  # Spokes + rango de Cloud DNS.
  advertised_ip_ranges = ["10.10.0.0/16", "10.20.0.0/16", "10.30.0.0/16", "35.199.192.0/19"]

  labels = {
    env         = "common"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "tunnels" {
  description = "Túneles creados."
  value       = module.vpn_hub.tunnel_names
}
