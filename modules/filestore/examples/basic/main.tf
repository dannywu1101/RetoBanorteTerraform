# Ejemplo: Filestore ZONAL de 1 TiB en dev, cifrado con su llave y solo por IP privada.
# OJO: cuesta (unos cientos de dólares al mes por 1 TiB); no se aplica en el sandbox.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "files_dev" {
  source = "../.."

  project_id     = "bnt-sandbox-ejemplo"
  name           = "bnt-dev-app-files"
  network_id     = "projects/bnt-sandbox-ejemplo/global/networks/bnt-dev-spoke"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-ejemplo/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/filestore"
  nfs_ip_ranges  = ["10.10.0.0/20"]

  # Solo en dev del sandbox, para poder destruirla.
  deletion_protection = false

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "ejemplo"
    managed_by  = "terraform"
  }
}

output "export_path" {
  description = "Ruta NFS para montar el recurso compartido."
  value       = module.files_dev.export_path
}
