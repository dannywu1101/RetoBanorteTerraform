# Logs y auditoría de toda la organización en un proyecto central
# (CLAUDE.md §3.6 "Detectar"). El proyecto, la llave y el bucket viven aquí
# porque 1-org va antes que 2-security: todavía no hay keyrings (decisión 1).

locals {
  labels = {
    env         = "common"
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  logs_region = "us-central1"

  # Mismo filtro que el sink de 6-observability: auditoría, firewall, flow
  # logs de las VPC y GKE.
  sink_filter = join(" OR ", [
    "logName:\"cloudaudit.googleapis.com\"",
    "logName:\"compute.googleapis.com%2Ffirewall\"",
    "logName:\"compute.googleapis.com%2Fvpc_flows\"",
    "resource.type=\"k8s_cluster\"",
  ])

  logs_kms_key = module.logs_kms.key_ids["logs"]
}

module "logs_project" {
  source = "../../modules/project"

  folder_key      = "common"
  function        = "logs"
  sequence        = var.logs_project_sequence
  folder_id       = module.folders.folder_ids["common"]
  billing_account = var.billing_account

  apis = [
    "cloudkms.googleapis.com",
    "logging.googleapis.com",
    "storage.googleapis.com",
  ]

  labels = local.labels
}

# Agente de Cloud Storage del proyecto de logs: es quien cifra el bucket con
# nuestra llave. Solo se puede leer cuando el proyecto ya existe.
data "google_storage_project_service_account" "logs" {
  project = module.logs_project.project_id

  depends_on = [module.logs_project]
}

# OJO: keyrings y llaves no se pueden borrar en GCP.
module "logs_kms" {
  source = "../../modules/kms"

  project_id   = module.logs_project.project_id
  keyring_name = "bnt-common-logs-usc1-kr"
  location     = local.logs_region

  keys = {
    logs = { storage = "serviceAccount:${data.google_storage_project_service_account.logs.email_address}" }
  }

  labels = local.labels

  # Necesita la API de Cloud KMS, que habilita el módulo del proyecto.
  depends_on = [module.logs_project]
}

module "logs_bucket" {
  source = "../../modules/storage"

  project_id     = module.logs_project.project_id
  name           = "bnt-common-logs-${module.logs_project.project_number}"
  location       = local.logs_region
  kms_key        = local.logs_kms_key
  retention_days = var.log_retention_days
  labels         = local.labels

  # El agente de Storage debe tener permiso sobre la llave antes de crear el bucket.
  depends_on = [module.logs_kms]
}

# Un solo sink para la organización, sus carpetas y sus proyectos.
resource "google_logging_organization_sink" "central" {
  name             = "bnt-common-org-sink"
  org_id           = var.org_id
  destination      = "storage.googleapis.com/${module.logs_bucket.name}"
  include_children = true
  filter           = local.sink_filter
}

# La identidad del sink (una cuenta de servicio de Google) solo puede crear objetos.
resource "google_storage_bucket_iam_member" "sink_writer" {
  bucket = module.logs_bucket.name
  role   = "roles/storage.objectCreator"
  member = google_logging_organization_sink.central.writer_identity
}

# Auditoría de acceso a datos en todos los servicios de la organización (CIS 2.1).
resource "google_organization_iam_audit_config" "this" {
  org_id  = var.org_id
  service = "allServices"

  audit_log_config {
    log_type = "ADMIN_READ"
  }

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
