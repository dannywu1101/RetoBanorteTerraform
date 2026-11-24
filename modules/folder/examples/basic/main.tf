# Ejemplo: las cinco carpetas de la jerarquía de CLAUDE.md, sección 3.1.
# La regla de nombre exige 3 o más caracteres, por eso qa se llama "qa-env"
# (ver "Desviaciones" en el PR).
# Los IDs son ficticios.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "folders" {
  source = "../.."

  parent = "organizations/123456789012"

  folders = {
    bootstrap = "bootstrap"
    common    = "common"
    dev       = "dev"
    qa        = "qa-env"
    prod      = "prod"
  }
}

output "folder_ids" {
  description = "IDs de las carpetas."
  value       = module.folders.folder_ids
}
