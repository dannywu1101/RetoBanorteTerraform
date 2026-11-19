# Las APIs se declaran aquí para cumplir "cero recursos manuales". Incluye
# compute, dns y servicenetworking, que se habían habilitado a mano con gcloud;
# declararlas sobre APIs ya activas no cambia nada, solo las pone bajo código.

locals {
  apis = toset([
    "cloudkms.googleapis.com",             # llave del estado
    "cloudresourcemanager.googleapis.com", # leer el proyecto y su IAM
    "compute.googleapis.com",              # 3-networks
    "dns.googleapis.com",                  # 3-networks
    "iam.googleapis.com",                  # cuentas de servicio
    "iamcredentials.googleapis.com",       # tokens de corta duración para WIF
    "secretmanager.googleapis.com",        # clave de la VPN real
    "servicenetworking.googleapis.com",    # Private Service Access
    "serviceusage.googleapis.com",         # habilitar APIs
    "storage.googleapis.com",              # bucket de estado
    "sts.googleapis.com",                  # intercambio de tokens de GitHub (WIF)
  ])
}

resource "google_project_service" "this" {
  for_each = local.apis

  project = var.project_id
  service = each.value

  # Apagar una API al destruir rompería todo lo que la usa en otras etapas.
  disable_on_destroy         = false
  disable_dependent_services = false
}
