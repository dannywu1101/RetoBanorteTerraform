# Ejemplo: perímetro de prod en modo auditoría. Todos los valores son ficticios.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "perimetro_prod" {
  source = "../.."

  organization_id = "000000000000" # ficticio
  project_numbers = {
    prod_app = "111111111111" # ficticio
  }

  ingress_identities = {
    pipeline = "serviceAccount:bnt-common-tf-apply@bnt-sandbox-ejemplo.iam.gserviceaccount.com"
  }
}

output "perimeter_name" {
  description = "Nombre del perímetro."
  value       = module.perimetro_prod.perimeter_name
}
