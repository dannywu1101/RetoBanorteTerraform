# Ejemplo: las políticas por defecto sobre una carpeta, primero en modo auditoría.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "org_policies" {
  source = "../.."

  parent  = "folders/123456789012"
  dry_run = true
}

output "policy_names" {
  description = "Nombres de las políticas creadas."
  value       = module.org_policies.policy_names
}
