# Ejemplo: proyecto de aplicación de dev, adjunto a la Shared VPC del hub.
# Los valores son ficticios.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "project_dev" {
  source = "../.."

  folder_key              = "dev"
  function                = "app"
  folder_id               = "folders/123456789012"
  billing_account         = "ABCDEF-123456-ABCDEF"
  apis                    = ["compute.googleapis.com", "container.googleapis.com"]
  shared_vpc_host_project = "bnt-common-net-hub"

  labels = {
    env         = "dev"
    app         = "app"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "project_id" {
  description = "ID del proyecto creado."
  value       = module.project_dev.project_id
}
