# Ejemplo mínimo: hub con sus dos subredes y reenvío DNS a la oficina.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "hub" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"

  subnets = {
    usc1 = { region = "us-central1", cidr = "10.0.0.0/24" }
    use4 = { region = "us-east4", cidr = "10.0.1.0/24" }
  }

  onprem_cidrs       = ["192.168.0.0/16"]
  onprem_dns_domain  = "banorte.onprem."
  onprem_dns_servers = ["192.168.0.53"]

  labels = {
    env         = "common"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "hub_network" {
  description = "Self-link de la VPC del hub."
  value       = module.hub.network_self_link
}
