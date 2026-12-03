# Service agents: cuentas que Google usa para que cada servicio cifre y
# descifre los datos con NUESTRA llave. Sus emails siguen un formato fijo con
# el número de proyecto, así que se conocen desde el plan.

# Cloud SQL y Secret Manager no crean su agente hasta que se usa el servicio;
# estos recursos lo crean ya, para poder darle permiso sobre la llave.
resource "google_project_service_identity" "cloud_sql" {
  provider = google-beta

  project = var.project_id
  service = "sqladmin.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "secret_manager" {
  provider = google-beta

  project = var.project_id
  service = "secretmanager.googleapis.com"
}

resource "google_project_service_identity" "artifact_registry" {
  provider = google-beta

  project = var.project_id
  service = "artifactregistry.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "redis" {
  provider = google-beta

  project = var.project_id
  service = "redis.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "cloud_run" {
  provider = google-beta

  project = var.project_id
  service = "run.googleapis.com"

  depends_on = [google_project_service.this]
}

# Backup and DR (módulo backup-dr, ADR 0023): el agente aparece solo con el
# primer recurso de Backup and DR; se crea ya para darle permiso sobre la llave
# sql de prod ANTES de que exista la asociación (sin ese permiso falla).
# https://docs.cloud.google.com/backup-disaster-recovery/docs/configuration/set-up-cmek
resource "google_project_service_identity" "backup_dr" {
  provider = google-beta

  project = var.project_id
  service = "backupdr.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "filestore" {
  provider = google-beta

  project = var.project_id
  service = "file.googleapis.com"

  depends_on = [google_project_service.this]
}

data "google_storage_project_service_account" "this" {
  project = var.project_id
}

locals {
  project_number = data.google_project.this.number

  agents = {
    cloud_sql      = "serviceAccount:service-${local.project_number}@gcp-sa-cloud-sql.iam.gserviceaccount.com"
    secret_manager = "serviceAccount:service-${local.project_number}@gcp-sa-secretmanager.iam.gserviceaccount.com"
    storage        = "serviceAccount:${data.google_storage_project_service_account.this.email_address}"
    gke            = "serviceAccount:service-${local.project_number}@container-engine-robot.iam.gserviceaccount.com"
    compute        = "serviceAccount:service-${local.project_number}@compute-system.iam.gserviceaccount.com"

    artifact_registry = "serviceAccount:service-${local.project_number}@gcp-sa-artifactregistry.iam.gserviceaccount.com"
    redis             = "serviceAccount:service-${local.project_number}@cloud-redis.iam.gserviceaccount.com"
    cloud_run         = "serviceAccount:service-${local.project_number}@serverless-robot-prod.iam.gserviceaccount.com"
    backup_dr         = "serviceAccount:service-${local.project_number}@gcp-sa-backupdr.iam.gserviceaccount.com"
  }
}
