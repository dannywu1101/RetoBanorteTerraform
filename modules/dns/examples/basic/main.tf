# Ejemplo mínimo: DNS del spoke de dev, integrado con el hub.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "dns_dev" {
  source = "../.."

  project_id     = "bnt-sandbox-ejemplo"
  env            = "dev"
  network_id     = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-net-spoke-vpc"
  hub_network_id = "projects/bnt-sandbox-ejemplo/global/networks/bnt-common-net-hub-vpc"

  onprem_dns_domain = "banorte.onprem."

  labels = {
    env         = "dev"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "private_zone" {
  description = "Dominio de la zona privada de dev."
  value       = module.dns_dev.private_zone_dns_name
}
