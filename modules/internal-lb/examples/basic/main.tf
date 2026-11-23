# Ejemplo: balanceador interno de dev con NEG zonales de GKE, solo HTTP
# (prueba en dev mientras no haya certificado; TODO(Banorte)).

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "ilb_dev" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  env        = "dev"
  region     = "us-central1"

  network    = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-net-spoke-vpc"
  subnetwork = "projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"

  proxy_only_subnet = {
    id     = "projects/bnt-sandbox-ejemplo/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-proxy-snet"
    region = "us-central1"
    cidr   = "10.10.32.0/23"
  }

  backends = {
    usc1-a = {
      group                 = "projects/bnt-sandbox-ejemplo/zones/us-central1-a/networkEndpointGroups/neg-demo"
      max_rate_per_endpoint = 100
    }
  }

  health_check     = { port = 8080 }
  allow_plain_http = true

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "ip_address" {
  description = "IP privada del balanceador."
  value       = module.ilb_dev.ip_address
}
