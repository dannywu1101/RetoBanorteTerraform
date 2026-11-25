# Respaldo de Cloud SQL con Backup and DR (CLAUDE.md, sección 3.6): un respaldo
# diario con retención configurable (30 días) y recuperación a un punto en el
# tiempo (PITR) gobernada por el plan.
#
# Efectos que hay que conocer antes de aplicar (ADR 0023):
#   - Backup and DR REEMPLAZA los respaldos nativos de Cloud SQL: una instancia
#     no puede usar los dos. Hay que apagar backup_configuration en modules/cloud-sql.
#   - Asociar puede reiniciar la instancia.
#   - No se puede asociar una réplica, y una réplica promovida no hereda la
#     asociación: el runbook de conmutación debe volver a asociarla.
#   - La bóveda no admite llave propia (CMEK) en el proveedor google 6.x: deuda
#     de la regla 4, ver ADR 0023.

locals {
  # Nombres con la convención bnt-<entorno>-<función>.
  vault_id       = "bnt-${var.env}-backup-vault"
  plan_id        = "bnt-${var.env}-sql-daily"
  association_id = "bnt-${var.env}-sql-primary"

  sql_resource_type = "sqladmin.googleapis.com/Instance"
}

# Bóveda: guarda los respaldos como inmutables e indelebles hasta que pasa la
# retención mínima.
resource "google_backup_dr_backup_vault" "this" {
  project         = var.project_id
  location        = var.region
  backup_vault_id = local.vault_id
  description     = "Respaldos de Cloud SQL de ${var.env} (Backup and DR). Administrada con Terraform."
  labels          = var.labels

  # La API pide la duración en segundos.
  backup_minimum_enforced_retention_duration = "${var.vault_min_retention_days * 86400}s"

  # El valor por defecto (WITHIN_ORGANIZATION) necesita una organización de GCP y
  # el sandbox no la tiene (CLAUDE.md, sección 2). WITHIN_PROJECT es la opción
  # más estricta: solo el proyecto puede usar la bóveda.
  access_restriction = "WITHIN_PROJECT"
}

# Plan: cuándo y por cuánto tiempo se respalda. En Backup and DR el PITR se
# configura aquí con log_retention_days.
resource "google_backup_dr_backup_plan" "this" {
  project        = var.project_id
  location       = var.region
  backup_plan_id = local.plan_id
  description    = "Respaldo diario de Cloud SQL de ${var.env}, ${var.retention_days} días, con PITR."
  resource_type  = local.sql_resource_type
  backup_vault   = google_backup_dr_backup_vault.this.id

  log_retention_days = var.pitr_log_retention_days

  backup_rules {
    rule_id               = "daily"
    backup_retention_days = var.retention_days

    standard_schedule {
      recurrence_type = "DAILY"
      time_zone       = "UTC"

      backup_window {
        start_hour_of_day = var.backup_start_hour
      }
    }
  }
}

# Asociación: aplica el plan a la instancia primaria. Formato del recurso para
# Cloud SQL: projects/<proyecto>/instances/<instancia>.
resource "google_backup_dr_backup_plan_association" "this" {
  project                    = var.project_id
  location                   = var.region
  backup_plan_association_id = local.association_id
  resource_type              = local.sql_resource_type
  resource                   = "projects/${var.project_id}/instances/${var.instance_id}"
  backup_plan                = google_backup_dr_backup_plan.this.name
}
