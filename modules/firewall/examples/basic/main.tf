# Ejemplo mínimo: firewall del spoke de dev como política de red.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "firewall_dev" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  env        = "dev"
  network_id = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-net-spoke-vpc"

  internal_cidrs  = ["10.10.0.0/16"]
  other_env_cidrs = ["10.20.0.0/16", "10.30.0.0/16"]
  onprem_cidrs    = ["192.168.0.0/16"]

  # La oficina solo puede llegar por HTTPS.
  onprem_allowed_ports = [
    { protocol = "tcp", ports = ["443"] },
  ]
}

output "rule_priorities" {
  description = "Reglas activas y su prioridad."
  value       = module.firewall_dev.rule_priorities
}
