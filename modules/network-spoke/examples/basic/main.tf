# Ejemplo mínimo: un hub y el spoke de dev conectados por peering, en un solo
# proyecto (modo sandbox).

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

locals {
  project_id = "bnt-sandbox-ejemplo"

  labels = {
    env         = "dev"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

module "hub" {
  source = "../../../network-hub"

  project_id = local.project_id
  subnets = {
    usc1 = { region = "us-central1", cidr = "10.0.0.0/24" }
  }
  labels = merge(local.labels, { env = "common" })
}

module "spoke_dev" {
  source = "../.."

  project_id = local.project_id
  env        = "dev"

  subnets = {
    usc1 = {
      region = "us-central1"
      cidr   = "10.10.0.0/20"
      secondary_ranges = {
        gke-pods     = "10.10.64.0/18"
        gke-services = "10.10.128.0/20"
      }
    }
  }

  proxy_only_subnets = {
    usc1 = { region = "us-central1", cidr = "10.10.32.0/23" }
  }

  psa_cidr = "10.10.240.0/20"

  hub_network_self_link = module.hub.network_self_link
  hub_network_name      = module.hub.network_name
  other_env_cidrs       = ["10.20.0.0/16", "10.30.0.0/16"]

  labels = local.labels
}

output "dev_subnets" {
  description = "Subredes del spoke de dev."
  value       = module.spoke_dev.subnets
}
